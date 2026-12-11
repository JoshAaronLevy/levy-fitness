import SwiftUI

struct WorkoutResultGroups: View {
  typealias EditResult = (PlannedSet.ID, (inout WorkoutResultEdit) -> Void) -> Void

  let rows: [WorkoutResultRow]
  var editResult: EditResult?

  var body: some View {
    let groups = Dictionary(grouping: rows) { $0.id.exerciseID }
    let firstRows = rows.filter { $0.id.occurrence == 1 }

    ForEach(firstRows) { first in
      let group = groups[first.id.exerciseID, default: []]
      WorkoutPanel(
        title: LocalizedStringKey(first.set.exerciseName),
        symbol: first.set.group.workoutSymbol, color: first.set.group.workoutColor
      ) {
        ForEach(group) { row in
          WorkoutResultItem(row: row, editResult: editResult)
          if row.id != group.last?.id { Divider() }
        }
      }
    }
  }
}

private struct WorkoutResultItem: View {
  @Environment(\.locale) private var locale
  @State private var expanded = false

  let row: WorkoutResultRow
  let editResult: WorkoutResultGroups.EditResult?

  var body: some View {
    if let editResult, row.paced != nil {
      DisclosureGroup(isExpanded: $expanded) {
        editor(using: editResult)
          .padding(.top, 8)
      } label: {
        summary
          .frame(minHeight: 44, alignment: .leading)
      }
    } else {
      summary
    }
  }

  private var summary: some View {
    let actual = row.actual(locale: locale)
    let color = resultColor(actual)

    return VStack(alignment: .leading, spacing: 6) {
      Text("Set \(row.id.occurrence)")
        .font(.subheadline.weight(.bold))
      Text(
        "Planned · \(row.set.counting.repLabel(row.set.reps)) · \(row.set.loadLabel(locale: locale))"
      )
      .font(.subheadline)
      .foregroundStyle(.secondary)
      Text(actualLabel(actual))
        .font(.subheadline.weight(.semibold).monospacedDigit())
        .foregroundStyle(color == nil ? Color.primary : WorkoutStyle.plum)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(color ?? WorkoutStyle.background, in: RoundedRectangle(cornerRadius: 9))
      if row.paced?.endedEarly == true {
        Text("Timer ended early")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      if row.recoveryIsUncertain {
        Label("Check reps around the estimated interruption", systemImage: "exclamationmark.circle")
          .font(.caption.weight(.semibold))
      }
    }
    .foregroundStyle(.primary)
    .frame(maxWidth: .infinity, alignment: .leading)
    .multilineTextAlignment(.leading)
    .padding(.vertical, 3)
  }

  private func resultColor(_ actual: WorkoutSetActual?) -> Color? {
    switch actual {
    case .performed: WorkoutStyle.mint
    case .skipped: WorkoutStyle.gold
    case .unreached: nil
    case nil: WorkoutStyle.peach
    }
  }

  private func actualLabel(_ actual: WorkoutSetActual?) -> String {
    switch actual {
    case .performed(let result):
      let reps =
        result.rightReps.map { "Left \(result.reps) · Right \($0)" }
        ?? row.set.counting.repLabel(result.reps)
      let load = row.set.loadBasis.label(weight: result.weightHundredths, locale: locale)
      return "Actual · \(reps) · \(load)"
    case .skipped:
      return "Skipped"
    case .unreached:
      return "Unreached"
    case nil:
      return "Check weight and reps"
    }
  }

  private func editor(using apply: @escaping WorkoutResultGroups.EditResult) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Toggle(
        "Skipped",
        isOn: Binding(
          get: { row.isSkipped }, set: { value in apply(row.id) { $0.skipped = value } })
      )
      .frame(minHeight: 44)

      if !row.isSkipped {
        if row.set.loadBasis != .bodyweight {
          input(
            row.set.loadBasis == .perDumbbell
              ? "Weight per dumbbell (lb)" : "Shared dumbbell weight (lb)",
            value: row.weightText(locale: locale), decimal: true
          ) { value in
            apply(row.id) { $0.weightText = value }
          }
        }

        input(row.alternating ? "Left reps" : "Reps", value: row.repsText) { value in
          apply(row.id) { $0.repsText = value }
        }
        if row.alternating {
          input("Right reps", value: row.rightRepsText) { value in
            apply(row.id) { $0.rightRepsText = value }
          }
        }
        if row.actual(locale: locale) == nil {
          Text(
            "Enter a whole number of reps, including zero, and a positive weight for dumbbell sets."
          )
          .font(.caption)
          .foregroundStyle(.red)
        }
      }
    }
  }

  private func input(
    _ title: String, value: String, decimal: Bool = false, onChange: @escaping (String) -> Void
  ) -> some View {
    WorkoutRow(title: LocalizedStringKey(title)) {
      TextField(title, text: Binding(get: { value }, set: { onChange($0) }))
        .keyboardType(decimal ? .decimalPad : .numberPad)
        .font(WorkoutStyle.numberFont)
        .multilineTextAlignment(.trailing)
        .padding(.horizontal, 10)
        .frame(minHeight: 44)
        .background(WorkoutStyle.background, in: RoundedRectangle(cornerRadius: 10))
        .accessibilityLabel("\(row.set.exerciseName), set \(row.id.occurrence), \(title)")
    }
  }
}
