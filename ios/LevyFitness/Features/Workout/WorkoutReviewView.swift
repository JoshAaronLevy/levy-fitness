import SwiftUI

struct WorkoutReviewView: View {
  @Environment(\.locale) private var locale
  @State private var confirmsDiscard = false

  let session: WorkoutSession
  let player: WorkoutPlayer
  let store: WorkoutSetupStore

  var body: some View {
    let rows = WorkoutResultRow.makeRows(session: session, edits: store.setup.reviewEdits ?? [:])
    let actuals = WorkoutResultRow.resolve(rows, locale: locale)

    WorkoutSetupPage {
      WorkoutHero(
        title: session.endedEarly ? "Workout review" : "That’s a wrap!",
        subtitle: session.endedEarly
          ? "Ended early. Review the sets you reached." : "Review your sets before logging.",
        symbol: session.endedEarly ? "list.clipboard" : "flag.checkered", color: WorkoutStyle.peach)

      WorkoutMetrics {
        WorkoutMetric(
          value: "\(session.pacedSets.count) of \(rows.count)", title: "Sets reached",
          symbol: "square.stack", color: WorkoutStyle.mint)
        WorkoutMetric(
          value: WorkoutTimeText.elapsed(session.elapsedMilliseconds), title: "Elapsed time",
          symbol: "clock", color: WorkoutStyle.lilac)
      }

      ViewThatFits(in: .horizontal) {
        HStack(spacing: 12) { reviewActions }
        VStack(alignment: .leading, spacing: 8) { reviewActions }
      }
      .buttonStyle(.bordered)
      .disabled(player.saveFailure == .checkpoint)

      SetupSaveNotice(store: store)
      if let failure = player.saveFailure {
        Label(
          failure == .discard
            ? "Couldn’t discard the workout. Try again." : "Couldn’t save the workout.",
          systemImage: "exclamationmark.circle"
        )
        .font(.subheadline)
      }

      if session.pauses.contains(where: { $0.reason == .estimatedInterruption }) {
        Label(
          "The workout resumed from its last saved point. Check the results around the estimated interruption.",
          systemImage: "exclamationmark.circle"
        )
        .font(.subheadline)
      }

      if !session.pacedSets.isEmpty {
        Text("Expand a set to edit its weight or reps.")
          .font(.subheadline)
          .foregroundStyle(.secondary)
      }
      WorkoutResultGroups(rows: rows, editResult: edit)
        .disabled(player.saveFailure == .checkpoint)
      WorkoutTimesView(session: session)
    } bottom: {
      if player.saveFailure == .checkpoint {
        Button("Retry save", action: player.retrySave)
          .buttonStyle(WorkoutActionStyle(accent: WorkoutStyle.peach, symbol: "arrow.clockwise"))
      } else {
        Button(player.saveFailure == .log ? "Retry save" : "Log workout") {
          if let actuals { player.logWorkout(actuals: actuals) }
        }
        .buttonStyle(
          WorkoutActionStyle(
            accent: WorkoutStyle.peach,
            symbol: player.saveFailure == .log ? "arrow.clockwise" : "checkmark")
        )
        .disabled(actuals == nil)
      }
    }
    .confirmationDialog(
      "Discard this workout?", isPresented: $confirmsDiscard, titleVisibility: .visible
    ) {
      Button("Discard workout", role: .destructive) { player.discardWorkout(id: session.id) }
      Button("Keep workout", role: .cancel) {}
    } message: {
      Text("This permanently removes this workout and its review edits.")
    }
  }

  @ViewBuilder
  private var reviewActions: some View {
    Button("Close review", systemImage: "xmark", action: player.deferReview)
      .frame(minHeight: 44)
    if session.canDiscard {
      Button(role: .destructive) {
        confirmsDiscard = true
      } label: {
        Label("Discard workout", systemImage: "trash")
      }
      .tint(.red)
      .frame(minHeight: 44)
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

  private struct PhaseTime: Identifiable {
    let id: String
    let milliseconds: Int
    let color: Color
  }

  var body: some View {
    let manual = session.pauses.filter { $0.reason == .manual }
    let interruptions = session.pauses.filter { $0.reason != .manual }
    let preparation =
      session.preparationElapsed.map {
        [PhaseTime(id: "First lift prep", milliseconds: $0, color: .blue)]
      } ?? []
    let times =
      preparation + [
        PhaseTime(id: "Warm-up", milliseconds: session.warmUpElapsed, color: WorkoutStyle.peach),
        PhaseTime(id: "Working sets", milliseconds: session.workElapsed, color: WorkoutStyle.lilac),
        PhaseTime(id: "Rest", milliseconds: session.restElapsed, color: WorkoutStyle.mint),
        PhaseTime(
          id: "Manual pauses (\(manual.count))", milliseconds: duration(of: manual),
          color: WorkoutStyle.gold),
        PhaseTime(
          id: "Interruptions (\(interruptions.count))", milliseconds: duration(of: interruptions),
          color: WorkoutStyle.link),
      ]

    WorkoutPanel(title: "Time breakdown", symbol: "clock", color: WorkoutStyle.gold) {
      let total = times.reduce(0.0) { $0 + Double($1.milliseconds) }
      if total > 0 {
        GeometryReader { geometry in
          HStack(spacing: 0) {
            ForEach(times) { phase in
              phase.color.frame(width: geometry.size.width * Double(phase.milliseconds) / total)
            }
          }
        }
        .frame(height: 12)
        .clipShape(Capsule())
        .accessibilityHidden(true)
      }
      ForEach(times) { phase in
        LabeledContent {
          Text(WorkoutTimeText.elapsed(phase.milliseconds)).monospacedDigit()
        } label: {
          HStack(spacing: 8) {
            Circle()
              .fill(phase.color)
              .overlay { Circle().strokeBorder(WorkoutStyle.plum.opacity(0.25), lineWidth: 1) }
              .frame(width: 10, height: 10)
              .accessibilityHidden(true)
            Text(phase.id)
          }
        }
        .font(.subheadline)
      }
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
    case .equipmentSetup:
      return "First lift setup"
    case .warmUp(let index):
      return session.warmUp.indices.contains(index) ? session.warmUp[index].name : "Warm-up"
    case .firstSetReady:
      return "Get Ready!"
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
