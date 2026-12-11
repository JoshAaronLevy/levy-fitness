import Foundation

enum WorkoutMode: String, Codable, CaseIterable, Identifiable {
  case structured, random

  var id: Self { self }
  var title: String { rawValue.capitalized }
}

struct ExerciseLoadKey: Codable, Hashable {
  let exerciseID: String
  let basis: LoadBasis
}

struct WorkoutExerciseTargets: Codable {
  let weightHundredths: Int?
  let repsByOccurrence: [Int: Int]
}

struct WorkoutPlanningDraft: Codable {
  struct Entry: Codable {
    var weightText: String?
    var repTexts: [Int: String] = [:]
  }

  let workoutID: UUID
  var entries: [ExerciseLoadKey: Entry] = [:]
  var preview: WorkoutPlan?
  var checkIns: [ExerciseLoadKey: ProgressionCheckIn]?

  init(workoutID: UUID = UUID()) {
    self.workoutID = workoutID
  }

  func answeredCheckIns(for sets: [PlannedSet]) -> [ProgressionCheckIn] {
    let counts = Dictionary(grouping: sets, by: \.loadKey).mapValues(\.count)
    return (checkIns ?? [:]).values.filter { counts[$0.exercise] == $0.setCount }
      .sorted { $0.exercise.exerciseID < $1.exercise.exerciseID }
  }
}

struct PlannedSet: Codable, Equatable, Identifiable {
  struct ID: Codable, Hashable {
    let workoutID: UUID
    let exerciseID: String
    let occurrence: Int
  }

  let id: ID
  let group: MuscleGroup
  let groupSlot: Int
  let exerciseName: String
  let reps: Int
  let counting: Exercise.Counting
  let loadBasis: LoadBasis
  let loadHundredths: Int?
  let setupCue: String
  let startingPhase: Exercise.Phase
  let liftCue: String
  let lowerCue: String
  var loadKey: ExerciseLoadKey { ExerciseLoadKey(exerciseID: id.exerciseID, basis: loadBasis) }

  func loadLabel(locale: Locale) -> String {
    loadBasis.label(weight: loadHundredths, locale: locale)
  }
}

extension LoadBasis {
  func label(weight: Int?, locale: Locale) -> String {
    let pounds = DumbbellRange.display(weight, locale: locale)
    switch self {
    case .perDumbbell: return "\(pounds) lbs"
    case .sharedDumbbell: return "\(pounds) lbs"
    case .bodyweight: return "Bodyweight"
    }
  }
}

struct WorkoutPlan: Codable, Identifiable {
  let id: UUID
  let mode: WorkoutMode
  let room: EquipmentRoom
  let equipment: Set<Equipment>
  let groups: [MuscleGroup]
  let structuredSets: [PlannedSet]
  let order: [PlannedSet.ID]
  let timing: WorkoutTiming
  var estimatedMilliseconds: Int
  var checkIns: [ProgressionCheckIn]?

  struct PreviewSet: Identifiable {
    let set: PlannedSet
    let instruction: EquipmentInstruction

    var id: PlannedSet.ID { self.set.id }
  }

  var exerciseTargets: [ExerciseLoadKey: WorkoutExerciseTargets] {
    Dictionary(grouping: structuredSets, by: \.loadKey).compactMapValues { sets in
      guard let first = sets.first else { return nil }
      let reps = Dictionary(
        sets.map { ($0.id.occurrence, $0.reps) }, uniquingKeysWith: { first, _ in first })
      return WorkoutExerciseTargets(weightHundredths: first.loadHundredths, repsByOccurrence: reps)
    }
  }

  var previewSets: [PreviewSet] {
    let sets = Dictionary(
      structuredSets.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    var dumbbells = PlannedDumbbells()
    return order.compactMap { id in
      guard let set = sets[id] else { return nil }
      return PreviewSet(set: set, instruction: dumbbells.prepare(for: set))
    }
  }

  func matches(draft: WorkoutDraft, sets: [PlannedSet]) -> Bool {
    room == draft.room && equipment == draft.equipment && groups == draft.groups
      && structuredSets == sets
  }

  init?(id: UUID, mode: WorkoutMode, draft: WorkoutDraft, sets: [PlannedSet]) {
    let timing = WorkoutTiming.standard
    guard !sets.isEmpty, Set(sets.map(\.id)).count == sets.count,
      let estimatedMilliseconds = timing.duration(of: sets)
    else { return nil }
    self.id = id
    self.mode = mode
    room = draft.room
    equipment = draft.equipment
    groups = draft.groups
    structuredSets = sets
    order = mode == .structured ? sets.map(\.id) : Self.randomOrder(for: sets)
    self.timing = timing
    self.estimatedMilliseconds = estimatedMilliseconds
    checkIns = draft.planning?.answeredCheckIns(for: sets)
  }

  private static func randomOrder(for sets: [PlannedSet]) -> [PlannedSet.ID] {
    var remaining = sets
    var order: [PlannedSet.ID] = []

    while let draw = remaining.randomElement() {
      var exerciseID = draw.id.exerciseID
      if exerciseID == order.last?.exerciseID,
        remaining.contains(where: { $0.id.exerciseID != exerciseID }),
        let redraw = remaining.randomElement()
      {
        exerciseID = redraw.id.exerciseID
      }
      guard let next = remaining.firstIndex(where: { $0.id.exerciseID == exerciseID }) else {
        break
      }
      order.append(remaining.remove(at: next).id)
    }
    return order
  }
}

struct WorkoutTiming: Codable {
  static let readyCountdownMilliseconds = 10_000
  static let preparationCountdownMilliseconds = 15_000

  let warmUpMilliseconds: Int
  let liftMilliseconds: Int
  let lowerMilliseconds: Int
  let restMilliseconds: Int

  static let standard = Self(
    warmUpMilliseconds: 120_000, liftMilliseconds: 1_500, lowerMilliseconds: 3_000,
    restMilliseconds: 45_000)

  func duration(of sets: [PlannedSet]) -> Int? {
    var total =
      2 * Self.preparationCountdownMilliseconds + warmUpMilliseconds
      + max(0, sets.count - 1) * restMilliseconds
    for set in sets {
      let millisecondsPerRep = (liftMilliseconds + lowerMilliseconds) * set.counting.cyclesPerRep
      let work = set.reps.multipliedReportingOverflow(by: millisecondsPerRep)
      let next = total.addingReportingOverflow(work.partialValue)
      guard !work.overflow && !next.overflow else { return nil }
      total = next.partialValue
    }
    return total
  }
}

enum EquipmentInstruction {
  case setAside
  case setOne(Int)
  case useOne(Int)
  case setOther(Int)
  case setBoth(Int)
  case keepBoth(Int)

  func label(locale: Locale) -> String {
    switch self {
    case .setAside: return "Set the dumbbells aside"
    case .setOne(let weight): return "Set one dumbbell to \(pounds(weight, locale: locale))"
    case .useOne(let weight): return "Use one dumbbell at \(pounds(weight, locale: locale))"
    case .setOther(let weight): return "Set the other dumbbell to \(pounds(weight, locale: locale))"
    case .setBoth(let weight): return "Set both dumbbells to \(pounds(weight, locale: locale))"
    case .keepBoth(let weight): return "Keep both dumbbells at \(pounds(weight, locale: locale))"
    }
  }

  private func pounds(_ weight: Int, locale: Locale) -> String {
    "\(DumbbellRange.display(weight, locale: locale)) lb"
  }
}

private struct PlannedDumbbells {
  var first: Int?
  var second: Int?

  mutating func prepare(for set: PlannedSet) -> EquipmentInstruction {
    guard let weight = set.loadHundredths else { return .setAside }

    switch set.loadBasis {
    case .bodyweight:
      return .setAside
    case .sharedDumbbell:
      if first == weight || second == weight { return .useOne(weight) }
      first = weight
      return .setOne(weight)
    case .perDumbbell:
      if first == weight && second == weight { return .keepBoth(weight) }
      let oneMatches = first == weight || second == weight
      first = weight
      second = weight
      return oneMatches ? .setOther(weight) : .setBoth(weight)
    }
  }
}
