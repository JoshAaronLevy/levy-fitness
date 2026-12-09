import SwiftUI

struct WorkoutPreviewView: View {
  @Environment(WorkoutPlayer.self) private var player
  @Environment(\.locale) private var locale
  @State private var showsOrder = false

  let store: WorkoutSetupStore

  var body: some View {
    if let plan = store.setup.draft.planning?.preview {
      let queue = plan.previewSets
      let duration = WorkoutTimeText.countdown(plan.estimatedMilliseconds)
      WorkoutSetupPage {
        Text("Workout preview")
          .font(WorkoutStyle.headingFont)
          .accessibilityAddTraits(.isHeader)

        SetupSaveNotice(store: store)
        if player.saveFailure == .start {
          Label("Couldn’t save the workout before starting.", systemImage: "exclamationmark.circle")
            .font(.subheadline)
        }
        modePicker(plan)

        Text("\(queue.count) working sets · Est. \(duration)")
          .font(.subheadline.weight(.semibold))
          .monospacedDigit()
          .accessibilityLabel(
            "\(queue.count) working sets. Estimated duration \(duration)."
          )

        if let first = queue.first {
          VStack(alignment: .leading, spacing: 8) {
            Text("Up first")
              .font(.subheadline.weight(.semibold))
              .foregroundStyle(.secondary)
            setDetails(first)
          }
          .padding(16)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(WorkoutStyle.surface, in: RoundedRectangle(cornerRadius: 18))
        }

        DisclosureGroup("Full set order", isExpanded: $showsOrder) {
          VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(queue.enumerated()), id: \.element.id) { index, entry in
              Divider()
              HStack(alignment: .top, spacing: 12) {
                Text("\(index + 1)")
                  .font(.subheadline.monospacedDigit().weight(.semibold))
                  .foregroundStyle(.secondary)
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
        .background(WorkoutStyle.surface, in: RoundedRectangle(cornerRadius: 18))
      } bottom: {
        if player.reviewDeferred {
          Button("Resume workout review", action: player.showReview)
            .buttonStyle(WorkoutActionStyle())
        } else {
          Button(player.saveFailure == .start ? "Retry save" : "Start workout") {
            if store.showsSaveError { store.save() }
            if !store.showsSaveError { player.start() }
          }
          .buttonStyle(WorkoutActionStyle())
        }
      }
    }
  }

  private func modePicker(_ plan: WorkoutPlan) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Picker(
        "Workout mode",
        selection: Binding(
          get: { plan.mode },
          set: { select($0) }
        )
      ) {
        ForEach(WorkoutMode.allCases) { mode in
          Text(mode.title).tag(mode)
        }
      }
      .pickerStyle(.segmented)

      Text(
        plan.mode == .structured
          ? "Finish each muscle group in order." : "Mix sets across exercises."
      )
      .font(.subheadline)
      .foregroundStyle(.secondary)
    }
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
