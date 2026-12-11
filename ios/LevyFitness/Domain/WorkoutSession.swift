import Foundation

enum WorkoutPhase: Codable, Hashable {
  case equipmentSetup
  case warmUp(Int)
  case firstSetReady
  case working(Int)
  case rest(next: Int)
  case review

  var canSkipWarmUps: Bool {
    switch self {
    case .equipmentSetup, .warmUp: true
    default: false
    }
  }
}

struct WorkoutPause: Codable, Identifiable {
  enum Reason: String, Codable {
    case manual, interruption, estimatedInterruption, storage

    var title: String {
      switch self {
      case .manual: "Manual pause"
      case .interruption: "Automatic interruption"
      case .estimatedInterruption: "Estimated interruption"
      case .storage: "Save interruption"
      }
    }
  }

  let id: UUID
  let reason: Reason
  let phase: WorkoutPhase
  let startedAt: Date
  var endedAt: Date?
  var durationMilliseconds: Int?
}

struct PacedWorkoutSet: Codable, Identifiable {
  let id: PlannedSet.ID
  let completedCycles: Int
  let endedEarly: Bool
  let performedAt: Date

  var leftReps: Int { completedCycles / 2 + completedCycles % 2 }
  var rightReps: Int { completedCycles / 2 }
}

struct WorkoutSession: Codable {
  static let currentSchemaVersion = 1

  let schemaVersion: Int
  let plan: WorkoutPlan
  let warmUp: [WarmUpMove]
  let startedAt: Date
  private(set) var endedAt: Date?
  private(set) var phase = WorkoutPhase.equipmentSetup
  private(set) var phaseElapsed = 0
  private var shortenedRestDuration: Int?
  private(set) var lastCheckpointAt: Date
  private(set) var preparationElapsed: Int?
  private(set) var warmUpElapsed = 0
  private(set) var workElapsed = 0
  private(set) var restElapsed = 0
  private(set) var pacedSets: [PacedWorkoutSet] = []
  private(set) var pauses: [WorkoutPause] = []
  private(set) var endedEarly = false

  var id: UUID { plan.id }
  var openPause: WorkoutPause? { pauses.last.flatMap { $0.endedAt == nil ? $0 : nil } }
  var segmentDuration: Int { plan.timing.warmUpMilliseconds / warmUp.count }
  var cycleDuration: Int { plan.timing.lowerMilliseconds + plan.timing.liftMilliseconds }
  var restDuration: Int { shortenedRestDuration ?? plan.timing.restMilliseconds }
  var elapsedMilliseconds: Int {
    (preparationElapsed ?? 0) + warmUpElapsed + workElapsed + restElapsed
      + pauses.reduce(0) { $0 + ($1.durationMilliseconds ?? 0) }
  }

  var canDiscard: Bool {
    guard phase == .review else { return false }
    let exercises = Dictionary(grouping: plan.structuredSets, by: \.id.exerciseID)
    let completedCycles = Dictionary(
      pacedSets.map { ($0.id, $0.completedCycles) }, uniquingKeysWith: max)
    let completedExercises = exercises.values.filter { sets in
      sets.allSatisfy { set in
        completedCycles[set.id, default: 0] / set.counting.cyclesPerRep >= set.reps
      }
    }.count
    return completedExercises * 4 < exercises.count
  }

  init(plan: WorkoutPlan, warmUp: [WarmUpMove], startedAt: Date) {
    schemaVersion = Self.currentSchemaVersion
    self.plan = plan
    self.warmUp = warmUp
    self.startedAt = startedAt
    lastCheckpointAt = startedAt
  }

  func duration(for queue: [WorkoutPlan.PreviewSet]) -> Int {
    switch phase {
    case .equipmentSetup, .firstSetReady: WorkoutTiming.preparationCountdownMilliseconds
    case .warmUp: segmentDuration
    case .working(let index):
      queue[index].set.reps * queue[index].set.counting.cyclesPerRep * cycleDuration
    case .rest: restDuration
    case .review: 0
    }
  }

  func nextCheckpoint(in queue: [WorkoutPlan.PreviewSet]) -> Int {
    let untilCheckpoint: Int
    if case .working(let index) = phase {
      let firstPhaseDuration =
        queue[index].set.startingPhase == .lift
        ? plan.timing.liftMilliseconds : plan.timing.lowerMilliseconds
      let offsetInCycle = phaseElapsed % cycleDuration
      let boundary = offsetInCycle < firstPhaseDuration ? firstPhaseDuration : cycleDuration
      untilCheckpoint = boundary - offsetInCycle
    } else {
      untilCheckpoint = 3_000
    }
    return min(duration(for: queue) - phaseElapsed, untilCheckpoint)
  }

  mutating func advance(
    by delta: Int, through now: Date, queue: [WorkoutPlan.PreviewSet]
  ) {
    var unspent = delta
    while phase != .review {
      let remaining = duration(for: queue) - phaseElapsed
      if unspent < remaining {
        phaseElapsed += unspent
        break
      }

      phaseElapsed += remaining
      unspent -= remaining
      let boundary = now.addingTimeInterval(-Double(unspent) / 1_000)
      finishPhase(at: boundary, queue: queue)
    }
    lastCheckpointAt = now
  }

  mutating func pause(_ reason: WorkoutPause.Reason, at date: Date) {
    guard phase != .review, openPause == nil else { return }
    pauses.append(WorkoutPause(id: UUID(), reason: reason, phase: phase, startedAt: date))
    lastCheckpointAt = date
  }

  mutating func closePause(at date: Date, durationMilliseconds: Int) {
    guard let open = openPause else { return }
    pauses[pauses.count - 1].endedAt = max(date, open.startedAt)
    pauses[pauses.count - 1].durationMilliseconds = durationMilliseconds
    lastCheckpointAt = date
  }

  mutating func skipWarmUps(at date: Date, queue: [WorkoutPlan.PreviewSet]) -> Bool {
    guard phase.canSkipWarmUps else { return false }
    finishPhase(at: date, queue: queue)
    phase = .firstSetReady
    lastCheckpointAt = date
    return true
  }

  mutating func shortenRest() -> Bool {
    let countdown = WorkoutTiming.readyCountdownMilliseconds
    guard case .rest = phase, restDuration - phaseElapsed > countdown else { return false }
    shortenedRestDuration = phaseElapsed + countdown
    return true
  }

  mutating func finishSetEarly(at date: Date, queue: [WorkoutPlan.PreviewSet]) {
    guard case .working = phase else { return }
    finishPhase(at: date, queue: queue, earlySet: true)
    lastCheckpointAt = date
  }

  mutating func endWorkout(at date: Date, queue: [WorkoutPlan.PreviewSet]) {
    guard phase != .review else { return }
    finishPhase(at: date, queue: queue, earlySet: true)
    endedEarly = true
    finishWorkout(at: date)
    lastCheckpointAt = date
  }

  private mutating func finishPhase(
    at date: Date, queue: [WorkoutPlan.PreviewSet], earlySet: Bool = false
  ) {
    switch phase {
    case .equipmentSetup:
      preparationElapsed = (preparationElapsed ?? 0) + phaseElapsed
      phase = warmUp.isEmpty ? .firstSetReady : .warmUp(0)
    case .warmUp(let index):
      warmUpElapsed += phaseElapsed
      phase = warmUp.indices.contains(index + 1) ? .warmUp(index + 1) : .firstSetReady
    case .firstSetReady:
      preparationElapsed = (preparationElapsed ?? 0) + phaseElapsed
      phase = .working(0)
    case .working(let index):
      workElapsed += phaseElapsed
      pacedSets.append(
        PacedWorkoutSet(
          id: queue[index].id, completedCycles: phaseElapsed / cycleDuration,
          endedEarly: earlySet, performedAt: date))
      if queue.indices.contains(index + 1) {
        phase = .rest(next: index + 1)
      } else {
        finishWorkout(at: date)
      }
    case .rest(let next):
      restElapsed += phaseElapsed
      shortenedRestDuration = nil
      phase = .working(next)
    case .review:
      return
    }
    phaseElapsed = 0
  }

  private mutating func finishWorkout(at date: Date) {
    phase = .review
    endedAt = date
  }
}

struct WorkoutRepFrame {
  enum Side: Equatable { case left, right }

  let rep: Int
  let side: Side?
  let phase: Exercise.Phase
  let fill: Double
  let phaseRemaining: Int

  init(set: PlannedSet, timing: WorkoutTiming, elapsed: Int) {
    let cycle = timing.liftMilliseconds + timing.lowerMilliseconds
    let cycleIndex = elapsed / cycle
    let cyclesPerRep = set.counting.cyclesPerRep
    rep = cycleIndex / cyclesPerRep + 1
    side = cyclesPerRep == 2 ? (cycleIndex.isMultiple(of: 2) ? .left : .right) : nil

    let startsLifting = set.startingPhase == .lift
    let firstDuration = startsLifting ? timing.liftMilliseconds : timing.lowerMilliseconds
    let offset = elapsed % cycle
    let isFirst = offset < firstDuration
    let isLifting = startsLifting == isFirst
    let phaseElapsed = isFirst ? offset : offset - firstDuration
    let phaseDuration = isLifting ? timing.liftMilliseconds : timing.lowerMilliseconds
    let fraction = Double(phaseElapsed) / Double(phaseDuration)
    phase = isLifting ? .lift : .lower
    fill = isLifting ? fraction : 1 - fraction
    phaseRemaining = phaseDuration - phaseElapsed
  }
}
