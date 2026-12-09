import SwiftUI

struct WorkoutReviewView: View {
  @Environment(\.locale) private var locale

  let session: WorkoutSession
  let player: WorkoutPlayer
  let store: WorkoutSetupStore

  var body: some View {
    let rows = WorkoutResultRow.makeRows(session: session, edits: store.setup.reviewEdits ?? [:])
    let actuals = WorkoutResultRow.resolve(rows, locale: locale)

    WorkoutSetupPage {
      VStack(alignment: .leading, spacing: 8) {
        Text("Workout review")
          .font(WorkoutStyle.headingFont)
          .accessibilityAddTraits(.isHeader)
        Text(
          "\(session.pacedSets.count) of \(rows.count) sets reached · \(WorkoutTimeText.elapsed(session.elapsedMilliseconds)) elapsed"
        )
        .font(.headline.monospacedDigit())
        if session.endedEarly {
          Text("Ended early").foregroundStyle(.secondary)
        }
        if !session.pacedSets.isEmpty {
          Text("Expand any set to correct its weight or reps.")
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        Button("Close review", action: player.deferReview)
          .buttonStyle(.bordered)
          .frame(minHeight: 44)
          .disabled(player.saveFailure == .checkpoint)
      }

      SetupSaveNotice(store: store)
      if player.saveFailure != nil {
        Label("Couldn’t save the workout.", systemImage: "exclamationmark.circle")
          .font(.subheadline)
      }

      if session.pauses.contains(where: { $0.reason == .estimatedInterruption }) {
        Label(
          "The workout resumed from its last saved point. Check the results around the estimated interruption.",
          systemImage: "exclamationmark.circle"
        )
        .font(.subheadline)
      }

      WorkoutResultGroups(rows: rows, editResult: edit)
        .disabled(player.saveFailure == .checkpoint)
      WorkoutTimesView(session: session)
    } bottom: {
      if player.saveFailure == .checkpoint {
        Button("Retry save", action: player.retrySave)
          .buttonStyle(WorkoutActionStyle())
      } else {
        Button(player.saveFailure == .log ? "Retry save" : "Log workout") {
          if let actuals { player.logWorkout(actuals: actuals) }
        }
        .buttonStyle(WorkoutActionStyle())
        .disabled(actuals == nil)
      }
    }
  }

  private func edit(_ id: PlannedSet.ID, with change: (inout WorkoutResultEdit) -> Void) {
    store.update { setup in
      var edits = setup.reviewEdits ?? [:]
      change(&edits[id, default: WorkoutResultEdit()])
      setup.reviewEdits = edits
    }
  }
}

struct WorkoutTimesView: View {
  let session: WorkoutSession

  var body: some View {
    let manual = session.pauses.filter { $0.reason == .manual }
    let interruptions = session.pauses.filter { $0.reason != .manual }

    WorkoutResultPanel(title: "Time") {
      timeRow("Warm-up", milliseconds: session.warmUpElapsed)
      timeRow("Working sets", milliseconds: session.workElapsed)
      timeRow("Rest", milliseconds: session.restElapsed)
      timeRow("Manual pauses (\(manual.count))", milliseconds: duration(of: manual))
      timeRow("Interruptions (\(interruptions.count))", milliseconds: duration(of: interruptions))
      if !session.pauses.isEmpty {
        DisclosureGroup("Pause details") {
          VStack(alignment: .leading, spacing: 10) {
            ForEach(session.pauses) { pause in
              VStack(alignment: .leading, spacing: 2) {
                timeRow(pause.reason.title, milliseconds: pause.durationMilliseconds ?? 0)
                Text(
                  "\(pauseLocation(pause.phase)) · \(pause.startedAt.formatted(date: .omitted, time: .shortened))"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
              }
            }
          }
          .padding(.top, 8)
        }
      }
    }
  }

  private func timeRow(_ label: String, milliseconds: Int) -> some View {
    LabeledContent(label, value: WorkoutTimeText.elapsed(milliseconds))
      .font(.subheadline.monospacedDigit())
  }

  private func duration(of pauses: [WorkoutPause]) -> Int {
    pauses.reduce(0) { $0 + ($1.durationMilliseconds ?? 0) }
  }

  private func pauseLocation(_ phase: WorkoutPhase) -> String {
    switch phase {
    case .warmUp(let index):
      return session.warmUp.indices.contains(index) ? session.warmUp[index].name : "Warm-up"
    case .working(let index):
      guard let set = plannedSet(at: index) else { return "Working set" }
      return "\(set.exerciseName), set \(set.id.occurrence)"
    case .rest(let next):
      guard let set = plannedSet(at: next) else { return "Rest" }
      return "Rest before \(set.exerciseName)"
    case .review:
      return "Review"
    }
  }

  private func plannedSet(at index: Int) -> PlannedSet? {
    guard session.plan.order.indices.contains(index) else { return nil }
    let id = session.plan.order[index]
    return session.plan.structuredSets.first { $0.id == id }
  }
}

struct WorkoutResultPanel<Content: View>: View {
  let title: LocalizedStringKey
  @ViewBuilder let content: () -> Content

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(title)
        .font(.title3.weight(.semibold))
        .accessibilityAddTraits(.isHeader)
      content()
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(WorkoutStyle.surface, in: RoundedRectangle(cornerRadius: 18))
  }
}
