import Foundation
import Observation

@Observable
@MainActor
final class WorkoutPlayer {
  enum SaveFailure: Equatable {
    case start, checkpoint, log, discard
  }

  private let store: WorkoutSetupStore
  private let warmUps: WarmUpCatalog
  private let clock = ContinuousClock()
  @ObservationIgnored private var sceneIsActive = false
  @ObservationIgnored private var runningSince: ContinuousClock.Instant?
  @ObservationIgnored private var pauseStarted: ContinuousClock.Instant?

  private(set) var session: WorkoutSession?
  private(set) var queue: [WorkoutPlan.PreviewSet] = []
  private(set) var runID: UUID?
  private(set) var saveFailure: SaveFailure?
  private(set) var reviewDeferred = false
  private(set) var earnedLevels: [ExerciseProgression.LevelGain] = []

  var isRunning: Bool { runID != nil }

  init(store: WorkoutSetupStore, warmUps: WarmUpCatalog) {
    self.store = store
    self.warmUps = warmUps
    guard var restored = store.setup.session else { return }

    queue = restored.plan.previewSets
    if restored.phase != .review && restored.openPause == nil {
      restored.pause(.estimatedInterruption, at: restored.lastCheckpointAt)
      saveCheckpoint(restored, at: clock.now, wallTime: .now)
    } else {
      session = restored
    }
  }

  func start() {
    guard sceneIsActive, session == nil, let plan = store.setup.draft.planning?.preview else {
      return
    }
    let queue = plan.previewSets
    guard !queue.isEmpty, queue.count == plan.structuredSets.count else { return }

    let next = WorkoutSession(plan: plan, warmUp: warmUps.draw(), startedAt: .now)
    do {
      try store.start(next)
      self.queue = queue
      session = next
      saveFailure = nil
      earnedLevels = []
      beginRunning(at: clock.now)
    } catch {
      saveFailure = .start
    }
  }

  func setSceneActive(_ active: Bool) {
    sceneIsActive = active
    if !active { pause(reason: .interruption) }
  }

  func displayedElapsed(in session: WorkoutSession) -> Int {
    let total = session.phaseElapsed + elapsedSinceAnchor(at: clock.now)
    return min(total, session.duration(for: queue))
  }

  func runClock(for token: UUID) async {
    while !Task.isCancelled, runID == token, let runningSince, let session {
      let deadline = runningSince.advanced(by: .milliseconds(session.nextCheckpoint(in: queue)))
      do {
        try await clock.sleep(until: deadline, tolerance: .zero)
      } catch {
        return
      }
      guard !Task.isCancelled, runID == token, sceneIsActive else { return }
      checkpointRunningPhase()
    }
  }

  func pause(reason: WorkoutPause.Reason = .manual) {
    guard var next = session, isRunning else { return }
    let now = clock.now
    let date = Date.now
    next.advance(by: elapsedSinceAnchor(at: now), through: date, queue: queue)
    stopRunning()
    if next.phase != .review {
      next.pause(reason, at: date)
      pauseStarted = now
    }
    saveCheckpoint(next, at: now, wallTime: date)
  }

  func resume() {
    guard sceneIsActive, saveFailure == nil, var next = session, next.openPause != nil else {
      return
    }
    let now = clock.now
    let date = Date.now
    closePause(in: &next, at: now, wallTime: date)
    saveCheckpoint(next, at: now, wallTime: date, resumeAfterSave: true)
  }

  func skipWarmUps() {
    guard sceneIsActive, isRunning, saveFailure == nil, var next = session,
      next.phase.canSkipWarmUps
    else { return }
    let now = clock.now
    let date = Date.now
    next.advance(by: elapsedSinceAnchor(at: now), through: date, queue: queue)
    guard next.skipWarmUps(at: date, queue: queue) else { return }
    saveCheckpoint(next, at: now, wallTime: date, resumeAfterSave: true)
  }

  func shortenRest() {
    guard sceneIsActive, isRunning, saveFailure == nil, var next = session,
      case .rest = next.phase
    else { return }
    let phase = next.phase
    let now = clock.now
    let date = Date.now
    next.advance(by: elapsedSinceAnchor(at: now), through: date, queue: queue)
    guard next.phase == phase, next.shortenRest() else { return }
    saveCheckpoint(next, at: now, wallTime: date, resumeAfterSave: true)
  }

  func finishSetEarly(at index: Int) {
    let phase = WorkoutPhase.working(index)
    guard sceneIsActive, saveFailure == nil, var next = session, next.phase == phase,
      isRunning || next.openPause != nil
    else { return }
    let now = clock.now
    let date = Date.now
    next.advance(by: elapsedSinceAnchor(at: now), through: date, queue: queue)
    guard next.phase == phase else { return }
    closePause(in: &next, at: now, wallTime: date)
    next.finishSetEarly(at: date, queue: queue)
    saveCheckpoint(next, at: now, wallTime: date, resumeAfterSave: true)
  }

  func endWorkout() {
    guard saveFailure == nil, var next = session, next.openPause != nil else { return }
    let now = clock.now
    let date = Date.now
    closePause(in: &next, at: now, wallTime: date)
    next.endWorkout(at: date, queue: queue)
    saveCheckpoint(next, at: now, wallTime: date)
  }

  func deferReview() {
    guard session?.phase == .review, saveFailure != .checkpoint else { return }
    if store.showsSaveError { store.save() }
    if !store.showsSaveError { reviewDeferred = true }
  }

  func showReview() {
    reviewDeferred = false
  }

  func discardWorkout(id: UUID) {
    guard let session, session.id == id, session.canDiscard, saveFailure != .checkpoint else {
      return
    }
    do {
      try store.discardWorkout(id: id)
      clearReview()
    } catch {
      saveFailure = .discard
    }
  }

  func logWorkout(actuals: [PlannedSet.ID: WorkoutSetActual]) {
    guard let session, session.phase == .review, saveFailure != .checkpoint else { return }
    do {
      earnedLevels = try store.log(session, actuals: actuals)
      clearReview()
    } catch {
      saveFailure = .log
    }
  }

  func dismissEarnedLevels() {
    earnedLevels = []
  }

  func retrySave() {
    switch saveFailure {
    case .start:
      start()
    case .checkpoint:
      if let session { saveCheckpoint(session, at: clock.now, wallTime: .now) }
    case .log, .discard, nil:
      return
    }
  }

  private func clearReview() {
    session = nil
    queue = []
    saveFailure = nil
    reviewDeferred = false
    stopRunning()
  }

  private func checkpointRunningPhase() {
    guard var next = session, let runningSince else { return }
    let now = clock.now
    let date = Date.now
    let elapsed = elapsedSinceAnchor(at: now)
    next.advance(by: elapsed, through: date, queue: queue)
    saveCheckpoint(
      next, at: now, wallTime: date, continueFrom: runningSince.advanced(by: .milliseconds(elapsed))
    )
  }

  private func saveCheckpoint(
    _ next: WorkoutSession,
    at now: ContinuousClock.Instant,
    wallTime: Date,
    continueFrom: ContinuousClock.Instant? = nil,
    resumeAfterSave: Bool = false
  ) {
    do {
      try store.checkpoint(next)
      session = next
      saveFailure = nil
      if next.phase == .review {
        stopRunning()
      } else if resumeAfterSave {
        beginRunning(at: clock.now)
      } else if let continueFrom {
        runningSince = continueFrom
      }
    } catch {
      var paused = next
      if paused.phase != .review && paused.openPause == nil {
        paused.pause(.storage, at: wallTime)
        pauseStarted = now
      }
      session = paused
      stopRunning()
      saveFailure = .checkpoint
    }
  }

  private func beginRunning(at now: ContinuousClock.Instant) {
    runningSince = now
    runID = UUID()
  }

  private func stopRunning() {
    runningSince = nil
    runID = nil
  }

  private func elapsedSinceAnchor(at now: ContinuousClock.Instant) -> Int {
    guard let runningSince else { return 0 }
    return milliseconds(from: runningSince, to: now)
  }

  private func closePause(
    in next: inout WorkoutSession, at now: ContinuousClock.Instant, wallTime: Date
  ) {
    guard let pause = next.openPause else { return }
    let elapsed =
      pauseStarted.map { milliseconds(from: $0, to: now) }
      ?? Int(max(0, wallTime.timeIntervalSince(pause.startedAt)) * 1_000)
    next.closePause(at: wallTime, durationMilliseconds: elapsed)
    pauseStarted = nil
  }

  private func milliseconds(from start: ContinuousClock.Instant, to end: ContinuousClock.Instant)
    -> Int
  {
    let parts = start.duration(to: end).components
    return max(0, Int(parts.seconds) * 1_000 + Int(parts.attoseconds / 1_000_000_000_000_000))
  }
}
