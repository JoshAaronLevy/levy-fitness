import Foundation

enum EquipmentRoom: String, Codable, CaseIterable, Identifiable {
  case allEquipment, study

  var id: Self { self }

  var name: String {
    switch self {
    case .allEquipment: "All equipment"
    case .study: "Study"
    }
  }
}

struct WorkoutSetup: Codable {
  var ownedEquipment = Set(Equipment.allCases)
  var studyEquipment = Set(Equipment.allCases).subtracting([.chinUpBar, .dipBars])
  var draft = WorkoutDraft(room: .allEquipment, equipment: Set(Equipment.allCases))
  var session: WorkoutSession?
  var reviewEdits: [PlannedSet.ID: WorkoutResultEdit]?
  var progressionTimeZoneID: String?
  var lastStartedTargets: [ExerciseLoadKey: WorkoutExerciseTargets]?

  var progressionCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = progressionTimeZoneID.flatMap(TimeZone.init(identifier:)) ?? .current
    return calendar
  }

  func preset(for room: EquipmentRoom) -> Set<Equipment> {
    switch room {
    case .allEquipment: ownedEquipment
    case .study: studyEquipment.intersection(ownedEquipment)
    }
  }

  mutating func selectRoom(_ room: EquipmentRoom) {
    guard room != draft.room else { return }
    draft.room = room
    restorePreset()
  }

  mutating func restorePreset() {
    draft.equipment = preset(for: draft.room)
  }

  mutating func saveStudyPreset(_ equipment: Set<Equipment>) {
    let previous = preset(for: .study)
    studyEquipment = equipment.intersection(ownedEquipment)
    if draft.room == .study {
      let removedToday = previous.subtracting(draft.equipment)
      let addedToday = draft.equipment.subtracting(previous)
      draft.equipment = studyEquipment.subtracting(removedToday).union(addedToday)
    }
  }

  mutating func startFresh() {
    draft = WorkoutDraft(room: draft.room, equipment: preset(for: draft.room))
  }
}

struct WorkoutDraft: Codable {
  var room: EquipmentRoom
  var equipment: Set<Equipment>
  var groups: [MuscleGroup] = []
  var omittedExerciseIDs: Set<String> = []
  var preferredLoads: [String: LoadBasis] = [:]
  var extraSetExerciseIDs: [MuscleGroup: String] = [:]
  var planning: WorkoutPlanningDraft?

  struct Allocation: Identifiable {
    let exercise: Exercise
    let load: LoadBasis
    let setCount: Int

    var id: String { exercise.id }
    var loadKey: ExerciseLoadKey { ExerciseLoadKey(exerciseID: id, basis: load) }
  }

  func options(for group: MuscleGroup, in catalog: ExerciseCatalog) -> [Exercise] {
    catalog.exercises(for: group).filter { !$0.availableLoads(using: equipment).isEmpty }
  }

  func allocations(for group: MuscleGroup, in catalog: ExerciseCatalog) -> [Allocation] {
    let exercises = options(for: group, in: catalog).filter { !omittedExerciseIDs.contains($0.id) }
    let preferredExtra = extraSetExerciseIDs[group]
    let extraExercise = exercises.first { $0.id == preferredExtra } ?? exercises.first

    return exercises.compactMap { exercise in
      guard let load = load(for: exercise) else { return nil }
      let setCount =
        switch (group, exercises.count) {
        case (.legs, _): 2
        case (_, 1): 3
        case (_, 2) where exercise.id == extraExercise?.id: 2
        default: 1
        }
      return Allocation(exercise: exercise, load: load, setCount: setCount)
    }
  }

  func load(for exercise: Exercise) -> LoadBasis? {
    let available = exercise.availableLoads(using: equipment)
    return available.first { $0 == preferredLoads[exercise.id] } ?? available.first
  }

  mutating func toggleGroup(_ group: MuscleGroup) {
    if let index = groups.firstIndex(of: group) {
      groups.remove(at: index)
    } else {
      groups.append(group)
    }
  }

  mutating func moveGroup(_ group: MuscleGroup, by offset: Int) {
    guard let index = groups.firstIndex(of: group), groups.indices.contains(index + offset) else {
      return
    }
    groups.swapAt(index, index + offset)
  }

  mutating func include(_ exercise: Exercise, _ included: Bool) {
    if included {
      omittedExerciseIDs.remove(exercise.id)
    } else {
      omittedExerciseIDs.insert(exercise.id)
    }
  }

  mutating func editTargets(
    for key: ExerciseLoadKey, _ edit: (inout WorkoutPlanningDraft.Entry) -> Void
  ) {
    var planning = planning ?? WorkoutPlanningDraft()
    edit(&planning.entries[key, default: WorkoutPlanningDraft.Entry()])
    self.planning = planning
  }
}
