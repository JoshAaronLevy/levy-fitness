import Foundation

struct WorkoutPerformance: Codable, Equatable {
  let weightHundredths: Int?
  let reps: Int
  let rightReps: Int?

  var isPositive: Bool { reps > 0 || (rightReps ?? 0) > 0 }

  func isValid(for set: PlannedSet) -> Bool {
    reps >= 0
      && (set.counting.cyclesPerRep == 2 ? (rightReps ?? -1) >= 0 : rightReps == nil)
      && (set.loadBasis == .bodyweight ? weightHundredths == nil : (weightHundredths ?? 0) > 0)
  }
}

enum WorkoutSetActual: Codable, Equatable {
  case performed(WorkoutPerformance)
  case skipped
  case unreached

  var performance: WorkoutPerformance? {
    if case .performed(let performance) = self { return performance }
    return nil
  }

  static func pacedDefault(for set: PlannedSet, paced: PacedWorkoutSet?) -> Self {
    guard let paced else { return .unreached }
    let alternates = set.counting.cyclesPerRep == 2
    return .performed(
      WorkoutPerformance(
        weightHundredths: set.loadHundredths,
        reps: alternates ? paced.leftReps : paced.completedCycles,
        rightReps: alternates ? paced.rightReps : nil))
  }
}

struct LoggedWorkout: Codable {
  static let currentSchemaVersion = 1

  let schemaVersion: Int
  let session: WorkoutSession
  let actuals: [PlannedSet.ID: WorkoutSetActual]

  init?(session: WorkoutSession, actuals: [PlannedSet.ID: WorkoutSetActual]) {
    guard session.phase == .review, session.endedAt != nil,
      actuals.count == session.plan.structuredSets.count
    else { return nil }
    let reached = Set(session.pacedSets.map(\.id))
    for set in session.plan.structuredSets {
      guard let actual = actuals[set.id], (actual == .unreached) == !reached.contains(set.id)
      else { return nil }
      if let performance = actual.performance, !performance.isValid(for: set) { return nil }
    }
    schemaVersion = Self.currentSchemaVersion
    self.session = session
    self.actuals = actuals
  }

  var performedSets: Int { actuals.values.filter { $0.performance?.isPositive == true }.count }
}

struct WorkoutResultEdit: Codable {
  var weightText: String?
  var repsText: String?
  var rightRepsText: String?
  var skipped: Bool?
}

struct WorkoutResultRow: Identifiable {
  let set: PlannedSet
  let paced: PacedWorkoutSet?
  let baseline: WorkoutSetActual
  let edit: WorkoutResultEdit?
  let recoveryIsUncertain: Bool

  var id: PlannedSet.ID { self.set.id }
  var alternating: Bool { self.set.counting.cyclesPerRep == 2 }
  var isSkipped: Bool { edit?.skipped ?? (baseline == .skipped) }

  private var defaultPerformance: WorkoutPerformance? {
    baseline.performance ?? WorkoutSetActual.pacedDefault(for: set, paced: paced).performance
  }

  var repsText: String { edit?.repsText ?? String(defaultPerformance?.reps ?? 0) }
  var rightRepsText: String { edit?.rightRepsText ?? String(defaultPerformance?.rightReps ?? 0) }

  func weightText(locale: Locale) -> String {
    edit?.weightText ?? DumbbellRange.display(defaultPerformance?.weightHundredths, locale: locale)
  }

  func actual(locale: Locale) -> WorkoutSetActual? {
    guard paced != nil else { return .unreached }
    if isSkipped { return .skipped }
    guard let reps = parseReps(repsText) else { return nil }
    let performance = WorkoutPerformance(
      weightHundredths: set.loadBasis == .bodyweight
        ? nil : DumbbellRange.hundredths(from: weightText(locale: locale), locale: locale),
      reps: reps,
      rightReps: alternating ? parseReps(rightRepsText) : nil)
    return performance.isValid(for: set) ? .performed(performance) : nil
  }

  static func makeRows(
    session: WorkoutSession,
    actuals: [PlannedSet.ID: WorkoutSetActual] = [:],
    edits: [PlannedSet.ID: WorkoutResultEdit] = [:]
  ) -> [Self] {
    let pacedSets = Dictionary(
      session.pacedSets.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let uncertainSets = Set(
      session.pauses.compactMap { pause -> PlannedSet.ID? in
        guard pause.reason == .estimatedInterruption, case .working(let index) = pause.phase,
          session.plan.order.indices.contains(index)
        else { return nil }
        return session.plan.order[index]
      })
    return session.plan.structuredSets.map { set in
      let paced = pacedSets[set.id]
      return Self(
        set: set, paced: paced, baseline: actuals[set.id] ?? .pacedDefault(for: set, paced: paced),
        edit: edits[set.id], recoveryIsUncertain: uncertainSets.contains(set.id))
    }
  }

  static func resolve(_ rows: [Self], locale: Locale) -> [PlannedSet.ID: WorkoutSetActual]? {
    var actuals: [PlannedSet.ID: WorkoutSetActual] = [:]
    for row in rows {
      guard let actual = row.actual(locale: locale) else { return nil }
      actuals[row.id] = actual
    }
    return actuals
  }

  private func parseReps(_ text: String) -> Int? {
    guard let value = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)), value >= 0
    else { return nil }
    return value
  }
}
