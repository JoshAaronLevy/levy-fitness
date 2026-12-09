import Foundation
import SwiftData

@Model
final class SubmittedWorkoutSet {
  private(set) var workoutID: UUID
  private(set) var exerciseID: String
  private(set) var basisID: String
  private(set) var occurrence: Int
  private(set) var performedAt: Date
  private(set) var plannedReps: Int
  var actualWeightHundredths: Int?
  var actualReps: Int
  var otherSideReps: Int?

  init(
    set: PlannedSet,
    performedAt: Date,
    actualWeightHundredths: Int?,
    actualReps: Int,
    otherSideReps: Int?
  ) {
    workoutID = set.id.workoutID
    exerciseID = set.id.exerciseID
    basisID = set.loadBasis.rawValue
    occurrence = set.id.occurrence
    self.performedAt = performedAt
    plannedReps = set.reps
    self.actualWeightHundredths = actualWeightHundredths
    self.actualReps = actualReps
    self.otherSideReps = otherSideReps
  }

  var hasPositivePerformance: Bool {
    guard actualReps > 0 || (otherSideReps ?? 0) > 0 else { return false }
    return basisID == LoadBasis.bodyweight.rawValue || (actualWeightHundredths ?? 0) > 0
  }
}
