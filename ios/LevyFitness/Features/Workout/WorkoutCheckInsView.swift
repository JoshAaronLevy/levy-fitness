import Foundation
import SwiftUI

struct WorkoutCheckInOffer: Identifiable {
  let progress: ExerciseProgression
  let setCount: Int
  let suggestion: ProgressionSuggestion
  let decision: ProgressionCheckIn?
  let due: Bool
  let preferred: Bool
  let group: MuscleGroup
  let groupTargets: [Int]?
  let proposedGroupTargets: [Int]?

  var id: ExerciseLoadKey { progress.key }
}

struct WorkoutCheckInsView: View {
  @Environment(\.locale) private var locale
  let offers: [WorkoutCheckInOffer]
  let choose: (WorkoutCheckInOffer, ProgressionCheckIn.Choice) -> Void
  let openDialSettings: () -> Void

  var body: some View {
    if !offers.isEmpty {
      WorkoutPanel(
        title: "Progression check-ins", symbol: "arrow.up.right", color: WorkoutStyle.lilac
      ) {
        ForEach(offers) { offer in
          checkIn(offer)
          if offer.id != offers.last?.id { Divider() }
        }
      }
    }
  }

  private func checkIn(_ offer: WorkoutCheckInOffer) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(offer.progress.name).font(.headline)
      if offer.preferred && offer.decision == nil {
        Label("Suggested next step for \(offer.group.name)", systemImage: "arrow.up.right")
          .font(.subheadline.weight(.semibold))
      } else if offer.due && offer.decision == nil {
        Text("Check-in due").font(.subheadline.weight(.semibold))
      }

      if let latest = offer.progress.latestAttempt {
        Text(
          "Last workout · \(ProgressionLabels.attempt(latest, basis: offer.id.basis, locale: locale))"
        )
        .font(.caption)
        .foregroundStyle(.secondary)
      }

      if let decision = offer.decision {
        Text(
          decision.choice == .advance
            ? "Increase selected for this workout" : "Keeping current targets"
        )
        .font(.subheadline.weight(.semibold))
      } else {
        suggestion(offer)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder
  private func suggestion(_ offer: WorkoutCheckInOffer) -> some View {
    switch offer.suggestion {
    case .reps(let targets):
      let alternating = offer.progress.latestAttempt?.sets.first?.planned.counting.cyclesPerRep == 2
      let units = alternating ? "reps per side" : "reps"
      Button("Yes, use \(ProgressionLabels.targets(targets)) \(units)") { choose(offer, .advance) }
        .buttonStyle(.borderedProminent)
        .frame(minHeight: 44)
    case .weight(let weight):
      Button("Yes, use \(offer.id.basis.label(weight: weight, locale: locale))") {
        choose(offer, .advance)
      }
      .buttonStyle(.borderedProminent)
      .frame(minHeight: 44)
      Text("Starts this exercise at eight reps per set.")
        .font(.caption)
        .foregroundStyle(.secondary)
    case .keep(let message):
      Text(message).font(.subheadline).foregroundStyle(.secondary)
    case .repGoalMet:
      Text("Rep goal met").font(.subheadline.weight(.semibold))
    case .topSetting:
      Text("Top setting reached").font(.subheadline.weight(.semibold))
    case .dialLimitsNeeded:
      Button("Set dumbbell dial limits", action: openDialSettings)
        .buttonStyle(.bordered)
        .frame(minHeight: 44)
    }

    if let before = offer.groupTargets, let after = offer.proposedGroupTargets, before != after {
      Text(
        "\(offer.group.name) · \(ProgressionLabels.targets(before)) → \(ProgressionLabels.targets(after))"
      )
      .font(.caption)
      .foregroundStyle(.secondary)
    }
    if offer.due || offer.suggestion.isIncrease {
      Button("Keep for now") { choose(offer, .keep) }
        .frame(minHeight: 44)
    }
  }
}

enum ProgressionLabels {
  static func targets(_ reps: [Int]) -> String {
    reps.map(String.init).joined(separator: "/")
  }

  static func attempt(_ attempt: ExerciseProgression.Attempt, basis: LoadBasis, locale: Locale)
    -> String
  {
    attempt.sets.map { result($0.actual, basis: basis, locale: locale) }.joined(separator: " · ")
  }

  static func result(_ actual: WorkoutSetActual, basis: LoadBasis, locale: Locale) -> String {
    switch actual {
    case .performed(let value):
      let reps = value.rightReps.map { "L \(value.reps) / R \($0)" } ?? "\(value.reps) reps"
      return "\(reps) · \(basis.label(weight: value.weightHundredths, locale: locale))"
    case .skipped: return "Skipped"
    case .unreached: return "Unreached"
    }
  }

  static func day(_ date: Date, calendar: Calendar, locale: Locale) -> String {
    date.formatted(
      Date.FormatStyle(
        date: .abbreviated, time: .omitted, locale: locale, calendar: calendar,
        timeZone: calendar.timeZone))
  }

  static func timeAtLoad(since date: Date, now: Date, calendar: Calendar) -> String {
    let start = calendar.startOfDay(for: date)
    let end = calendar.startOfDay(for: now)
    let days = max(0, calendar.dateComponents([.day], from: start, to: end).day ?? 0)
    if days == 0 { return "Less than a day" }
    if days < 7 { return days == 1 ? "1 day" : "\(days) days" }
    let weeks = days / 7
    let remainder = days % 7
    let label = weeks == 1 ? "1 week" : "\(weeks) weeks"
    return remainder == 0 ? label : "\(label), \(remainder) \(remainder == 1 ? "day" : "days")"
  }
}
