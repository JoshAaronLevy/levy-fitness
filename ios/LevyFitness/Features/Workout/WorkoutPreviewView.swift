import SwiftUI

struct WorkoutPreviewView: View {
  @Environment(WorkoutPlayer.self) private var player
  @Environment(\.dynamicTypeSize) private var textSize
  @Environment(\.locale) private var locale
  @State private var showsOrder = false

  let store: WorkoutSetupStore

  var body: some View {
    if let plan = store.setup.draft.planning?.preview {
      let queue = plan.previewSets
      let duration = WorkoutTimeText.countdown(plan.estimatedMilliseconds)
      WorkoutSetupPage {
        WorkoutHero(title: "The game plan", symbol: "play.fill", color: WorkoutStyle.peach)

        SetupSaveNotice(store: store)
        if player.saveFailure == .start {
          Label("Couldn’t save the workout before starting.", systemImage: "exclamationmark.circle")
            .font(.subheadline)
        }
        modePicker(plan)

        WorkoutMetrics {
          WorkoutMetric(
            value: String(queue.count), title: "Working sets", symbol: "square.stack",
            color: WorkoutStyle.lilac)
          WorkoutMetric(
            value: duration, title: "Estimated time", symbol: "clock", color: WorkoutStyle.gold)
        }

        if let first = queue.first {
          WorkoutPanel(
            title: "Up first", symbol: first.set.group.workoutSymbol,
            color: first.set.group.workoutColor
          ) {
            setDetails(first)
          }
        }

        DisclosureGroup("Full set order", isExpanded: $showsOrder) {
          VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(queue.enumerated()), id: \.element.id) { index, entry in
              Divider()
              HStack(alignment: .top, spacing: 12) {
                Text("\(index + 1)")
                  .font(.subheadline.monospacedDigit().weight(.bold))
                  .foregroundStyle(WorkoutStyle.plum)
                  .padding(7)
                  .background(entry.set.group.workoutColor, in: RoundedRectangle(cornerRadius: 8))
                  .accessibilityLabel("Workout position \(index + 1)")
                setDetails(entry)
              }
              .padding(.vertical, 12)
            }
          }
        }
        .font(.headline)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .workoutCard()
      } bottom: {
        if player.reviewDeferred {
          Button("Resume workout review", action: player.showReview)
            .buttonStyle(WorkoutActionStyle(accent: WorkoutStyle.peach, symbol: "list.clipboard"))
        } else {
          Button(player.saveFailure == .start ? "Retry save" : "Start workout") {
            if store.showsSaveError { store.save() }
            if !store.showsSaveError { player.start() }
          }
          .buttonStyle(
            WorkoutActionStyle(
              accent: WorkoutStyle.peach,
              symbol: player.saveFailure == .start ? "arrow.clockwise" : "play.fill"))
        }
      }
      .navigationTitle("Workout preview")
      .navigationBarTitleDisplayMode(.inline)
    }
  }

  private func modePicker(_ plan: WorkoutPlan) -> some View {
    let layout =
      textSize >= .xxLarge
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
      : AnyLayout(HStackLayout(alignment: .top, spacing: 10))

    return VStack(alignment: .leading, spacing: 8) {
      Text("Workout mode")
        .font(.headline)
        .accessibilityAddTraits(.isHeader)
      layout {
        ForEach(WorkoutMode.allCases) { mode in
          modeButton(mode, selected: mode == plan.mode)
        }
      }
    }
  }

  private func modeButton(_ mode: WorkoutMode, selected: Bool) -> some View {
    let color = mode == .structured ? WorkoutStyle.mint : WorkoutStyle.lilac

    return Button {
      select(mode)
    } label: {
      VStack(alignment: .leading, spacing: 6) {
        HStack {
          WorkoutSymbol(
            name: mode == .structured ? "list.number" : "shuffle",
            color: selected ? WorkoutStyle.paper : color)
          Spacer()
          Image(systemName: selected ? "checkmark.circle.fill" : "circle")
            .font(.body.weight(.semibold))
            .accessibilityHidden(true)
        }
        Text(mode.title).font(.headline)
        Text(
          mode == .structured ? "Finish each muscle group in order." : "Mix sets across exercises."
        )
        .font(.subheadline)
        .foregroundStyle(selected ? WorkoutStyle.plum : Color.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .padding(12)
      .frame(maxWidth: .infinity, alignment: .leading)
      .foregroundStyle(selected ? WorkoutStyle.plum : Color.primary)
      .background(selected ? color : WorkoutStyle.surface, in: RoundedRectangle(cornerRadius: 16))
      .overlay {
        RoundedRectangle(cornerRadius: 16)
          .strokeBorder(selected ? WorkoutStyle.plum : WorkoutStyle.outline, lineWidth: 1)
          .allowsHitTesting(false)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  private func select(_ mode: WorkoutMode) {
    let draft = store.setup.draft
    guard var planning = draft.planning, let previous = planning.preview, previous.mode != mode,
      let preview = WorkoutPlan(
        id: previous.id, mode: mode, draft: draft, sets: previous.structuredSets)
    else { return }

    planning.preview = preview
    store.update { $0.draft.planning = planning }
  }

  private func setDetails(_ entry: WorkoutPlan.PreviewSet) -> some View {
    let set = entry.set
    return VStack(alignment: .leading, spacing: 4) {
      Text(set.exerciseName)
        .font(.headline)
      Text(
        "Set \(set.id.occurrence) · \(set.counting.repLabel(set.reps)) · \(set.loadLabel(locale: locale))"
      )
      .font(.subheadline)
      Text(entry.instruction.label(locale: locale))
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }
  }

}
