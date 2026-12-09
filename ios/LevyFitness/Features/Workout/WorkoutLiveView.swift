import Foundation
import SwiftUI

struct WorkoutLiveView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.locale) private var locale
  @ScaledMetric(relativeTo: .largeTitle) private var timerSize = 88.0
  @State private var confirmsEnd = false

  let session: WorkoutSession
  let player: WorkoutPlayer

  var body: some View {
    TimelineView(
      .animation(minimumInterval: reduceMotion ? 0.15 : 1.0 / 30, paused: !player.isRunning)
    ) {
      _ in
      let elapsed = player.displayedElapsed(in: session)
      GeometryReader { viewport in
        ZStack(alignment: .bottom) {
          WorkoutStyle.ink
          if case .working(let index) = session.phase, !reduceMotion {
            let frame = repFrame(at: elapsed, index: index)
            WorkoutStyle.mint
              .frame(height: viewport.size.height * frame.fill)
              .accessibilityHidden(true)
          }
          ScrollView {
            phaseContent(elapsed: elapsed)
              .frame(maxWidth: 520)
              .padding(.horizontal, 24)
              .padding(.vertical, 16)
              .frame(minHeight: viewport.size.height)
              .frame(maxWidth: .infinity)
          }
          .defaultScrollAnchor(.center)
        }
      }
    }
    .background(WorkoutStyle.ink.ignoresSafeArea())
    .foregroundStyle(.white)
    .tint(WorkoutStyle.mint)
    .safeAreaInset(edge: .bottom, spacing: 0) {
      controls
        .frame(maxWidth: 520)
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(WorkoutStyle.ink)
    }
    .confirmationDialog("End this workout?", isPresented: $confirmsEnd, titleVisibility: .visible) {
      Button("End workout", role: .destructive, action: player.endWorkout)
    } message: {
      Text("You can review and log the sets you reached.")
    }
  }

  @ViewBuilder
  private func phaseContent(elapsed: Int) -> some View {
    switch session.phase {
    case .warmUp(let index):
      let move = session.warmUp[index]
      let totalRemaining =
        session.plan.timing.warmUpMilliseconds - index * session.segmentDuration - elapsed
      VStack(spacing: 12) {
        Text("Warm-up · \(index + 1) of \(session.warmUp.count)")
          .font(.headline)
          .foregroundStyle(WorkoutStyle.mint)
        Spacer(minLength: 12)
        Text(move.name)
          .font(WorkoutStyle.headingFont)
          .accessibilityAddTraits(.isHeader)
        Text(move.cue)
          .font(.title3)
          .multilineTextAlignment(.center)
        countdown(milliseconds: session.segmentDuration - elapsed)
        Text("\(WorkoutTimeText.countdown(totalRemaining)) warm-up remaining")
          .font(.headline.monospacedDigit())
        Spacer(minLength: 12)
        nextLift("First lift", entry: player.queue[0])
      }
    case .working(let index):
      workingSet(at: elapsed, index: index)
    case .rest(let next):
      let remaining = session.plan.timing.restMilliseconds - elapsed
      let lastTen = remaining <= 10_000
      let atPulse =
        !reduceMotion && player.isRunning && remaining > 0
        && elapsed % 1_000 < 160
      VStack(spacing: 12) {
        Text("Rest")
          .font(WorkoutStyle.headingFont)
          .accessibilityAddTraits(.isHeader)
        Spacer(minLength: 12)
        countdown(milliseconds: remaining)
          .foregroundStyle(lastTen ? WorkoutStyle.mint : .white)
          .scaleEffect(lastTen && atPulse ? 1.06 : 1)
        Spacer(minLength: 12)
        nextLift("Next lift", entry: player.queue[next])
      }
    case .review:
      EmptyView()
    }
  }

  private func workingSet(at elapsed: Int, index: Int) -> some View {
    let entry = player.queue[index]
    let frame = repFrame(at: elapsed, index: index)

    return VStack(spacing: 12) {
      VStack(spacing: 4) {
        Text("Working set \(index + 1) of \(player.queue.count)")
          .font(.subheadline.monospacedDigit())
          .foregroundStyle(WorkoutStyle.mint)
        Text(entry.set.exerciseName)
          .font(.title2.weight(.semibold))
          .accessibilityAddTraits(.isHeader)
        Text(entry.set.loadLabel(locale: locale))
          .font(.headline)
      }
      .frame(maxWidth: .infinity)
      .padding(14)
      .background(WorkoutStyle.ink, in: RoundedRectangle(cornerRadius: 20))

      Spacer(minLength: 12)
      VStack(spacing: 8) {
        Text(frame.cue)
          .font(.title2.weight(.bold))
          .foregroundStyle(WorkoutStyle.mint)
        if let side = frame.side {
          Text(side)
            .font(.title2.weight(.semibold))
        }
        Text("\(frame.rep) of \(entry.set.reps)")
          .font(.system(.largeTitle, design: .monospaced, weight: .bold))
          .accessibilityLabel("Rep \(frame.rep) of \(entry.set.reps)")
        if reduceMotion {
          Text(WorkoutTimeText.countdown(frame.phaseRemaining))
            .font(.headline.monospacedDigit())
        }
      }
      .multilineTextAlignment(.center)
      .frame(maxWidth: .infinity)
      .padding(20)
      .background(WorkoutStyle.ink, in: RoundedRectangle(cornerRadius: 24))
      Spacer(minLength: 12)
    }
  }

  private func repFrame(at elapsed: Int, index: Int) -> WorkoutRepFrame {
    let playableElapsed = max(0, min(elapsed, session.duration(for: player.queue) - 1))
    return WorkoutRepFrame(
      set: player.queue[index].set, timing: session.plan.timing, elapsed: playableElapsed)
  }

  private func countdown(milliseconds: Int) -> some View {
    Text(WorkoutTimeText.countdown(milliseconds))
      .font(.system(size: timerSize, weight: .semibold, design: .monospaced))
      .lineLimit(1)
      .minimumScaleFactor(0.45)
  }

  private func nextLift(_ title: String, entry: WorkoutPlan.PreviewSet) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      Text(title)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(WorkoutStyle.mint)
      Text(entry.set.exerciseName)
        .font(.title3.weight(.bold))
      Text(
        "\(entry.set.loadLabel(locale: locale)) · \(entry.set.counting.repLabel(entry.set.reps))"
      )
      .font(.headline)
      Text(entry.instruction.label(locale: locale))
        .font(.subheadline)
      Text(entry.set.setupCue)
        .font(.subheadline)
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
  }

  @ViewBuilder
  private var controls: some View {
    if player.saveFailure == .checkpoint {
      VStack(spacing: 8) {
        Text("Couldn’t save workout progress")
          .font(.subheadline.weight(.semibold))
        Button("Retry save", action: player.retrySave)
          .buttonStyle(WorkoutActionStyle())
      }
    } else if let pause = session.openPause {
      VStack(spacing: 6) {
        Text(pause.reason == .manual ? "Paused" : "Paused · \(pause.reason.title)")
          .font(.subheadline.weight(.semibold))
        Button("Resume", action: player.resume)
          .buttonStyle(WorkoutActionStyle())
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 16) { pauseActions }
          VStack(spacing: 0) { pauseActions }
        }
      }
    } else {
      Button("Pause", systemImage: "pause.fill") { player.pause() }
        .buttonStyle(WorkoutActionStyle())
    }
  }

  @ViewBuilder
  private var pauseActions: some View {
    if case .working = session.phase {
      Button("Finish set early", action: player.finishSetEarly)
        .frame(minHeight: 44)
    }
    Button("End workout") { confirmsEnd = true }
      .frame(minHeight: 44)
  }
}

enum WorkoutTimeText {
  static func countdown(_ milliseconds: Int) -> String {
    let seconds = max(0, milliseconds) / 1_000 + (milliseconds % 1_000 > 0 ? 1 : 0)
    return display(seconds)
  }

  static func elapsed(_ milliseconds: Int) -> String {
    display(max(0, milliseconds) / 1_000)
  }

  private static func display(_ seconds: Int) -> String {
    "\(seconds / 60):\(String(format: "%02d", seconds % 60))"
  }
}
