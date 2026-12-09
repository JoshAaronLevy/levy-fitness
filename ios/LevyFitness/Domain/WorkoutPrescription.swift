import Foundation

struct WorkoutPrescription {
  let allocation: WorkoutDraft.Allocation
  let edits: WorkoutPlanningDraft.Entry?
  let history: [SubmittedWorkoutSet]
  let dial: DumbbellRange?
  let locale: Locale

  var lastPerformance: SubmittedWorkoutSet? { history.first }
  var usesDumbbells: Bool { allocation.load != .bodyweight }

  var weightText: String {
    edits?.weightText
      ?? DumbbellRange.display(lastPerformance?.actualWeightHundredths, locale: locale)
  }

  var weight: Int? {
    guard usesDumbbells, let value = DumbbellRange.hundredths(from: weightText, locale: locale),
      dial?.contains(value) ?? true
    else { return nil }
    return value
  }

  func repText(for occurrence: Int) -> String {
    if let text = edits?.repTexts[occurrence] { return text }
    if !usesDumbbells || weight != nil,
      let previous = history.first(where: {
        $0.occurrence == occurrence && $0.actualWeightHundredths == weight && $0.plannedReps > 0
      })
    {
      return String(previous.plannedReps)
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
