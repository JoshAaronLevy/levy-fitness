import Foundation
import Observation
import SwiftData

@Model
final class WorkoutSetupRecord {
  @Attribute(.unique) private(set) var id = "workout-setup"
  var data: Data

  init(data: Data) {
    self.data = data
  }
}

@Model
final class WorkoutLogRecord {
  @Attribute(.unique) private(set) var workoutID: UUID
  private(set) var startedAt: Date
  private(set) var data: Data
  private(set) var revision: Int?
  private(set) var uploadedRevision: Int?
  private(set) var uploadedOrigin: String?

  init(session: WorkoutSession, data: Data) {
    workoutID = session.id
    startedAt = session.startedAt
    self.data = data
    revision = 1
  }

  func decodedWorkout() -> LoggedWorkout? {
    guard revision != nil, let workout = try? JSONDecoder().decode(LoggedWorkout.self, from: data),
      workout.schemaVersion == LoggedWorkout.currentSchemaVersion
    else { return nil }
    return workout
  }

  func replace(data: Data, revision: Int) {
    self.data = data
    self.revision = revision
  }

  func isBackedUp(to origin: String) -> Bool {
    uploadedOrigin == origin && revision != nil && revision == uploadedRevision
  }

  func acknowledge(_ revision: Int, origin: String) {
    uploadedRevision = revision
    uploadedOrigin = origin
  }
}

@Observable
@MainActor
final class WorkoutSetupStore {
  let container: ModelContainer
  let catalog: ExerciseCatalog
  private(set) var setup: WorkoutSetup
  var showsSaveError = false
  var workoutDidChange: (() -> Void)?

  init(container: ModelContainer, catalog: ExerciseCatalog) throws {
    self.container = container
    self.catalog = catalog
    if let record = try Self.fetchRecord(in: container.mainContext) {
      let restored = try JSONDecoder().decode(WorkoutSetup.self, from: record.data)
      if let session = restored.session,
        session.schemaVersion != WorkoutSession.currentSchemaVersion
      {
        throw WorkoutStoreError.invalidSession
      }
      setup = restored
    } else {
      setup = WorkoutSetup()
    }
    if setup.progressionTimeZoneID == nil {
      setup.progressionTimeZoneID = TimeZone.current.identifier
    }
    if setup.lastStartedTargets == nil {
      setup.lastStartedTargets = setup.session?.plan.exerciseTargets
    }
    try adoptPreviouslyLoggedSessions()
  }

  func update(_ change: (inout WorkoutSetup) -> Void) {
    change(&setup)
    save()
  }

  func save() {
    do {
      try persist(setup)
      showsSaveError = false
    } catch {
      showsSaveError = true
    }
  }

  func start(_ session: WorkoutSession) throws {
    guard setup.session == nil, setup.draft.planning?.preview?.id == session.id else {
      throw WorkoutStoreError.invalidSession
    }
    var next = setup
    var targets = next.lastStartedTargets ?? [:]
    targets.merge(session.plan.exerciseTargets) { _, started in started }
    next.lastStartedTargets = targets
    next.startFresh()
    next.session = session
    next.reviewEdits = nil
    try persist(next)
    setup = next
    showsSaveError = false
  }

  func checkpoint(_ session: WorkoutSession) throws {
    guard setup.session?.id == session.id else { throw WorkoutStoreError.invalidSession }
    var next = setup
    next.session = session
    try persist(next)
    setup = next
  }

  func discardWorkout(id: UUID) throws {
    guard let session = setup.session, session.id == id, session.canDiscard else {
      throw WorkoutStoreError.invalidSession
    }
    var next = setup
    next.session = nil
    next.reviewEdits = nil
    try persist(next)
    setup = next
    showsSaveError = false
  }

  func log(_ session: WorkoutSession, actuals: [PlannedSet.ID: WorkoutSetActual]) throws
    -> [ExerciseProgression.LevelGain]
  {
    guard setup.session?.id == session.id, setup.session?.phase == .review,
      let workout = LoggedWorkout(session: session, actuals: actuals)
    else { throw WorkoutStoreError.invalidSession }
    let data = try JSONEncoder().encode(workout)
    let prior = try container.mainContext.fetch(FetchDescriptor<WorkoutLogRecord>())
      .compactMap { $0.decodedWorkout() }
    let progression = ProgressionHistory(
      workouts: prior + [workout], calendar: setup.progressionCalendar)
    let gains = progression.exercises.values.flatMap(\.levelGains).filter {
      $0.workoutID == session.id
    }
    .sorted { $0.exerciseName < $1.exerciseName }
    var next = setup
    next.session = nil
    next.reviewEdits = nil
    try persist(next) { context in
      context.insert(WorkoutLogRecord(session: session, data: data))
      try Self.replaceSubmittedSets(for: workout, in: context)
    }
    setup = next
    showsSaveError = false
    workoutDidChange?()
    return gains
  }

  func correct(
    _ record: WorkoutLogRecord, revision: Int, actuals: [PlannedSet.ID: WorkoutSetActual]
  ) throws {
    guard record.revision == revision, let old = record.decodedWorkout(),
      let workout = LoggedWorkout(session: old.session, actuals: actuals)
    else { throw WorkoutStoreError.invalidSession }
    let data = try JSONEncoder().encode(workout)
    try commit { context in
      record.replace(data: data, revision: revision + 1)
      try Self.replaceSubmittedSets(for: workout, in: context)
    }
    workoutDidChange?()
  }

  func hasLoggedWorkouts() throws -> Bool {
    let request = FetchDescriptor<WorkoutLogRecord>(predicate: #Predicate { $0.revision != nil })
    return try container.mainContext.fetchCount(request) > 0
  }

  func awaitingUpload(to origin: String) throws -> [BackupWorkout] {
    let request = FetchDescriptor<WorkoutLogRecord>(sortBy: [SortDescriptor(\.startedAt)])
    return try container.mainContext.fetch(request).compactMap { record in
      guard !record.isBackedUp(to: origin), let revision = record.revision,
        let document = record.decodedWorkout()
      else { return nil }
      return BackupWorkout(id: record.workoutID, revision: revision, document: document)
    }
  }

  func acknowledgeUpload(id: UUID, revision: Int, origin: String) throws {
    guard let record = try logRecord(id: id), let current = record.revision, current >= revision
    else { return }
    if record.uploadedOrigin == origin && (record.uploadedRevision ?? 0) >= revision { return }
    try commit { _ in record.acknowledge(revision, origin: origin) }
  }

  func needsRestore(id: UUID, revision: Int, origin: String) throws -> Bool {
    guard let record = try logRecord(id: id) else { return true }
    return !record.isBackedUp(to: origin) || revision > (record.revision ?? 0)
  }

  enum RestoreResult {
    case saved, current, keptLocal
  }

  func restoreWorkout(_ backup: BackupWorkout, origin: String) throws -> RestoreResult {
    let document = backup.document
    let session = document.session
    guard backup.id == session.id, backup.revision > 0,
      document.schemaVersion == LoggedWorkout.currentSchemaVersion,
      session.schemaVersion == WorkoutSession.currentSchemaVersion,
      LoggedWorkout(session: session, actuals: document.actuals) != nil
    else { throw BackupError.invalidResponse }
    let existing = try logRecord(id: backup.id)
    if let existing {
      guard existing.isBackedUp(to: origin) else { return .keptLocal }
      if backup.revision <= (existing.revision ?? 0) { return .current }
    }
    let data = try JSONEncoder().encode(document)
    try commit { context in
      let record: WorkoutLogRecord
      if let existing {
        record = existing
      } else {
        record = WorkoutLogRecord(session: session, data: data)
        context.insert(record)
      }
      record.replace(data: data, revision: backup.revision)
      record.acknowledge(backup.revision, origin: origin)
      try Self.replaceSubmittedSets(for: document, in: context)
    }
    return .saved
  }

  func backupProfile() throws -> BackupProfile {
    let profile = try container.mainContext.fetch(FetchDescriptor<EquipmentProfile>()).first
    let dial = profile.map {
      BackupProfile.Dial(
        lightest: $0.lightestDumbbellHundredths, heaviest: $0.heaviestDumbbellHundredths)
    }
    return BackupProfile(
      schemaVersion: 1, ownedEquipment: setup.ownedEquipment, studyEquipment: setup.studyEquipment,
      progressionTimeZoneID: setup.progressionCalendar.timeZone.identifier, dial: dial)
  }

  func restoreProfile(_ profile: BackupProfile) throws {
    guard profile.schemaVersion == 1, profile.studyEquipment.isSubset(of: profile.ownedEquipment),
      TimeZone(identifier: profile.progressionTimeZoneID) != nil
    else { throw BackupError.invalidResponse }
    let range = profile.dial.flatMap {
      DumbbellRange(lightestHundredths: $0.lightest, heaviestHundredths: $0.heaviest)
    }
    if profile.dial != nil && range == nil { throw BackupError.invalidResponse }

    var next = setup
    next.ownedEquipment = profile.ownedEquipment
    next.studyEquipment = profile.studyEquipment
    next.progressionTimeZoneID = profile.progressionTimeZoneID
    if next.draft.groups.isEmpty {
      next.restorePreset()
    } else {
      next.draft.equipment.formIntersection(next.ownedEquipment)
    }
    try persist(next) { context in
      let existing = try context.fetch(FetchDescriptor<EquipmentProfile>()).first
      if let range {
        if let existing {
          existing.setDumbbellRange(range)
        } else {
          context.insert(EquipmentProfile(range: range))
        }
      } else if let existing {
        context.delete(existing)
      }
    }
    setup = next
    showsSaveError = false
  }

  private func logRecord(id: UUID) throws -> WorkoutLogRecord? {
    var request = FetchDescriptor<WorkoutLogRecord>(predicate: #Predicate { $0.workoutID == id })
    request.fetchLimit = 1
    return try container.mainContext.fetch(request).first
  }

  private func adoptPreviouslyLoggedSessions() throws {
    let request = FetchDescriptor<WorkoutLogRecord>(predicate: #Predicate { $0.revision == nil })
    let legacy = try container.mainContext.fetch(request)
    guard !legacy.isEmpty else { return }
    try commit { context in
      for record in legacy {
        guard let session = try? JSONDecoder().decode(WorkoutSession.self, from: record.data),
          session.schemaVersion == WorkoutSession.currentSchemaVersion,
          session.id == record.workoutID
        else { continue }
        let rows = WorkoutResultRow.makeRows(session: session)
        let actuals = Dictionary(
          rows.map { ($0.id, $0.baseline) }, uniquingKeysWith: { first, _ in first })
        guard let workout = LoggedWorkout(session: session, actuals: actuals) else { continue }
        record.replace(data: try JSONEncoder().encode(workout), revision: 1)
        try Self.replaceSubmittedSets(for: workout, in: context)
      }
    }
  }

  private static func replaceSubmittedSets(for workout: LoggedWorkout, in context: ModelContext)
    throws
  {
    let workoutID = workout.session.id
    let request = FetchDescriptor<SubmittedWorkoutSet>(
      predicate: #Predicate { $0.workoutID == workoutID })
    for existing in try context.fetch(request) {
      context.delete(existing)
    }

    let planned = Dictionary(
      workout.session.plan.structuredSets.map { ($0.id, $0) },
      uniquingKeysWith: { first, _ in first })
    for paced in workout.session.pacedSets {
      guard let set = planned[paced.id], let actual = workout.actuals[paced.id]?.performance else {
        continue
      }
      context.insert(
        SubmittedWorkoutSet(
          set: set, performedAt: paced.performedAt, actualWeightHundredths: actual.weightHundredths,
          actualReps: actual.reps, otherSideReps: actual.rightReps))
    }
  }

  private func persist(
    _ next: WorkoutSetup, alongside changes: (ModelContext) throws -> Void = { _ in }
  ) throws {
    try commit { context in
      let data = try JSONEncoder().encode(next)
      if let record = try Self.fetchRecord(in: context) {
        record.data = data
      } else {
        context.insert(WorkoutSetupRecord(data: data))
      }
      try changes(context)
    }
  }

  private func commit(_ changes: (ModelContext) throws -> Void) throws {
    let context = container.mainContext
    do {
      try changes(context)
      try context.save()
    } catch {
      context.rollback()
      throw error
    }
  }

  private static func fetchRecord(in context: ModelContext) throws -> WorkoutSetupRecord? {
    var request = FetchDescriptor<WorkoutSetupRecord>()
    request.fetchLimit = 1
    return try context.fetch(request).first
  }

  private enum WorkoutStoreError: Error {
    case invalidSession
  }
}
