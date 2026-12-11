import Foundation

struct WorkoutPrescription {
  let allocation: WorkoutDraft.Allocation
  let edits: WorkoutPlanningDraft.Entry?
  let rememberedTargets: WorkoutExerciseTargets?
  let history: [SubmittedWorkoutSet]
  let dial: DumbbellRange?
  let locale: Locale

  var usesDumbbells: Bool { allocation.load != .bodyweight }
  var usesRememberedWeight: Bool {
    edits?.weightText == nil && rememberedTargets?.weightHundredths != nil
  }

  private var defaultWeight: Int? {
    rememberedTargets?.weightHundredths ?? history.first?.actualWeightHundredths
  }

  var weightText: String {
    edits?.weightText
      ?? DumbbellRange.display(defaultWeight, locale: locale)
  }

  var weight: Int? {
    guard usesDumbbells else { return nil }
    let candidate =
      if let text = edits?.weightText {
        DumbbellRange.hundredths(from: text, locale: locale)
      } else {
        defaultWeight
      }
    guard let value = candidate, value > 0, dial?.contains(value) ?? true else { return nil }
    return value
  }

  func repText(for occurrence: Int) -> String {
    if let text = edits?.repTexts[occurrence] { return text }
    let load = weight
    if !usesDumbbells || load != nil {
      if let rememberedTargets, rememberedTargets.weightHundredths == load,
        let reps = rememberedTargets.repsByOccurrence[occurrence], reps > 0
      {
        return String(reps)
      }
      if let previous = history.first(where: {
        $0.occurrence == occurrence && $0.actualWeightHundredths == load && $0.plannedReps > 0
      }) {
        return String(previous.plannedReps)
      }
    }
    return "8"
  }

  func reps(for occurrence: Int) -> Int? {
    let text = repText(for: occurrence).trimmingCharacters(in: .whitespacesAndNewlines)
    guard let reps = Int(text), reps > 0 else { return nil }
    return reps
  }

  func sets(workoutID: UUID, startingAt groupSlot: Int) -> [PlannedSet]? {
    let load = weight
    guard !usesDumbbells || load != nil else { return nil }
    let exercise = allocation.exercise
    var sets: [PlannedSet] = []

    for occurrence in 1...allocation.setCount {
      guard let reps = reps(for: occurrence) else { return nil }
      sets.append(
        PlannedSet(
          id: .init(workoutID: workoutID, exerciseID: exercise.id, occurrence: occurrence),
          group: exercise.group,
          groupSlot: groupSlot + occurrence - 1,
          exerciseName: exercise.name,
          reps: reps,
          counting: exercise.counting,
          loadBasis: allocation.load,
          loadHundredths: load,
          setupCue: exercise.setupCue,
          startingPhase: exercise.startingPhase,
          liftCue: exercise.liftCue,
          lowerCue: exercise.lowerCue))
    }
    return sets
  }
}
