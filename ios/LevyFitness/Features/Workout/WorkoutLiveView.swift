import Foundation
import SwiftUI

struct WorkoutLiveView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.dynamicTypeSize) private var textSize
  @Environment(\.locale) private var locale
  @ScaledMetric(relativeTo: .largeTitle) private var timerSize = 84.0
  @State private var confirmsEnd = false

  let session: WorkoutSession
  let player: WorkoutPlayer

  var body: some View {
    TimelineView(
      .animation(minimumInterval: reduceMotion ? 0.15 : 1.0 / 30, paused: !player.isRunning)
    ) { _ in
      let elapsed = player.displayedElapsed(in: session)
      phaseContent(elapsed: elapsed)
        .safeAreaInset(edge: .bottom, spacing: 0) {
          controls(at: elapsed)
            .frame(maxWidth: 520)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(WorkoutStyle.surface)
            .overlay(alignment: .top) { Divider() }
        }
    }
    .background(WorkoutStyle.background.ignoresSafeArea())
    .tint(WorkoutStyle.link)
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
      playbackPage { warmUp(at: elapsed, index: index) }
    case .working(let index):
      let entry = player.queue[index]
      let duration = session.duration(for: player.queue)
      let frame = WorkoutRepFrame(
        set: entry.set, timing: session.plan.timing, elapsed: max(0, min(elapsed, duration - 1)))
      playbackPage(fill: frame.fill, color: entry.set.group.workoutColor) {
        VStack(spacing: 14) {
          setHeading(entry.set, index: index)
          LiveRepCue(set: entry.set, frame: frame)
        }
      }
    case .rest(let next):
      playbackPage { rest(at: elapsed, next: next) }
    case .review:
      EmptyView()
    }
  }

  private func playbackPage<Content: View>(
    fill: Double = 0, color: Color = .clear, @ViewBuilder content: () -> Content
  ) -> some View {
    let page = content()
    return GeometryReader { viewport in
      ZStack(alignment: .bottom) {
        if !reduceMotion {
          color.opacity(0.58)
            .frame(height: viewport.size.height * fill)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
        }
        ScrollView {
          page
            .frame(maxWidth: 520)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(minHeight: viewport.size.height)
            .frame(maxWidth: .infinity)
        }
        .id(session.phase)
      }
    }
  }

  private func warmUp(at elapsed: Int, index: Int) -> some View {
    let move = session.warmUp[index]
    let appearance: (color: Color, symbol: String) =
      switch move.focus {
      case .upperBody: (WorkoutStyle.peach, "sparkles")
      case .lowerBody: (WorkoutStyle.gold, "shoe.fill")
      case .wholeBody: (WorkoutStyle.mint, "figure.walk")
      }
    let duration = session.segmentDuration
    let remaining = duration - elapsed
    let totalRemaining = session.plan.timing.warmUpMilliseconds - index * duration - elapsed

    return VStack(spacing: 14) {
      VStack(spacing: 9) {
        HStack(spacing: 10) {
          VStack(alignment: .leading, spacing: 3) {
            Text("Warm-up \(index + 1) of \(session.warmUp.count)")
              .font(.headline.monospacedDigit())
            Text(move.name)
              .font(WorkoutStyle.displayFont(size: 45))
              .accessibilityAddTraits(.isHeader)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          if textSize <= .xxLarge {
            WorkoutSticker(symbol: appearance.symbol)
          }
        }
        Text(move.cue)
          .font(.title2.weight(.semibold))
          .multilineTextAlignment(.leading)
          .frame(maxWidth: .infinity, alignment: .leading)
        countdown(remaining, label: "Time left for this move")
        Text("\(WorkoutTimeText.countdown(totalRemaining)) warm-up remaining")
          .font(.headline.monospacedDigit())
        if !reduceMotion {
          countdownTrack(remaining: remaining, duration: duration)
        }
      }
      .padding(18)
      .foregroundStyle(WorkoutStyle.plum)
      .workoutHeroCard(color: appearance.color)

      nextLift("First lift", entry: player.queue[0])
    }
  }

  private func setHeading(_ set: PlannedSet, index: Int) -> some View {
    HStack(alignment: .center, spacing: 12) {
      VStack(alignment: .leading, spacing: 3) {
        Text("Set \(index + 1) of \(player.queue.count)")
          .font(.headline.monospacedDigit())
        Text(set.exerciseName)
          .font(WorkoutStyle.headingFont)
          .accessibilityAddTraits(.isHeader)
        Text(set.loadLabel(locale: locale))
          .font(.title2.weight(.bold))
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      if textSize <= .xxLarge {
        WorkoutSymbol(name: set.group.workoutSymbol, color: set.group.workoutColor)
      }
    }
    .padding(16)
    .workoutCard()
  }

  private func rest(at elapsed: Int, next: Int) -> some View {
    let remaining = session.restDuration - elapsed
    let isFinalCountdown = remaining <= WorkoutTiming.readyCountdownMilliseconds
    let millisecondsIntoSecond = (1_000 - remaining % 1_000) % 1_000
    let pulseProgress = min(1, Double(millisecondsIntoSecond) / 320)
    let pulse =
      isFinalCountdown && remaining > 0 && player.isRunning && !reduceMotion
      ? 1 + 0.06 * sin(.pi * pulseProgress) : 1

    return VStack(spacing: 14) {
      VStack(spacing: 10) {
        Text(isFinalCountdown ? "Get ready" : "Rest")
          .font(WorkoutStyle.displayFont(size: 48))
          .accessibilityAddTraits(.isHeader)
        countdown(remaining, label: "Rest time remaining")
          .scaleEffect(pulse)
          .frame(maxWidth: .infinity)
          .background(
            isFinalCountdown ? WorkoutStyle.gold : WorkoutStyle.paper,
            in: RoundedRectangle(cornerRadius: 18))
        if !reduceMotion {
          countdownTrack(remaining: remaining, duration: session.plan.timing.restMilliseconds)
        }
      }
      .padding(18)
      .foregroundStyle(WorkoutStyle.plum)
      .workoutHeroCard(color: WorkoutStyle.lilac)

      nextLift("Next lift", entry: player.queue[next])
    }
  }

  private func countdown(_ milliseconds: Int, label: LocalizedStringKey) -> some View {
    Text(WorkoutTimeText.countdown(milliseconds))
      .font(.system(size: timerSize, weight: .black, design: .rounded).monospacedDigit())
      .lineLimit(1)
      .minimumScaleFactor(0.5)
      .accessibilityLabel(Text(label))
      .accessibilityValue(WorkoutTimeText.countdown(milliseconds))
  }

  private func countdownTrack(remaining: Int, duration: Int) -> some View {
    GeometryReader { track in
      Capsule()
        .fill(WorkoutStyle.plum)
        .frame(width: track.size.width * Double(max(0, remaining)) / Double(duration))
    }
    .frame(height: 7)
    .background(WorkoutStyle.plum.opacity(0.16), in: Capsule())
    .accessibilityHidden(true)
  }

  private func nextLift(_ title: LocalizedStringKey, entry: WorkoutPlan.PreviewSet) -> some View {
    let set = entry.set
    return VStack(alignment: .leading, spacing: 5) {
      HStack(spacing: 9) {
        WorkoutSymbol(name: set.group.workoutSymbol, color: set.group.workoutColor)
        Text(title)
          .font(.headline)
          .accessibilityAddTraits(.isHeader)
      }
      Text(set.exerciseName)
        .font(WorkoutStyle.headingFont)
      Text(set.loadLabel(locale: locale))
        .font(.title2.weight(.bold))
      Text(set.counting.repLabel(set.reps))
        .font(.title3.weight(.semibold))
      Text(entry.instruction.label(locale: locale))
        .font(.body.weight(.semibold))
      Text(set.setupCue)
        .font(.body)
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .workoutCard()
  }

  @ViewBuilder
  private func controls(at elapsed: Int) -> some View {
    if player.saveFailure == .checkpoint {
      VStack(spacing: 8) {
        Label("Couldn’t save workout progress", systemImage: "exclamationmark.circle")
          .font(.headline)
        Button("Retry save", action: player.retrySave)
          .buttonStyle(WorkoutActionStyle(accent: WorkoutStyle.peach, symbol: "arrow.clockwise"))
      }
    } else if let pause = session.openPause {
      VStack(spacing: 4) {
        Text("Paused")
          .font(.title2.weight(.bold))
          .accessibilityAddTraits(.isHeader)
        if pause.reason != .manual {
          Text(pause.reason.title)
            .font(.subheadline)
        }
        Button("Resume", action: player.resume)
          .buttonStyle(WorkoutActionStyle(accent: WorkoutStyle.mint, symbol: "play.fill"))
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 16) { pauseActions }
          VStack(spacing: 0) { pauseActions }
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
      }
    } else {
      VStack(spacing: 8) {
        if case .rest = session.phase {
          Button("Ready", action: player.shortenRest)
            .buttonStyle(WorkoutActionStyle(accent: WorkoutStyle.mint, symbol: "timer"))
            .accessibilityHint("Shortens the rest to ten seconds")
            .disabled(
              !player.isRunning
                || session.restDuration - elapsed <= WorkoutTiming.readyCountdownMilliseconds)
        } else if case .working(let index) = session.phase {
          Button("Finish Set") { player.finishSetEarly(at: index) }
            .buttonStyle(WorkoutActionStyle(accent: WorkoutStyle.peach, symbol: "checkmark"))
            .accessibilityHint("Records completed reps and ends this set")
        }
        Button("Pause", action: { player.pause() })
          .buttonStyle(WorkoutActionStyle(accent: WorkoutStyle.lilac, symbol: "pause.fill"))
      }
    }
  }

  @ViewBuilder
  private var pauseActions: some View {
    if case .working(let index) = session.phase {
      Button("Finish set early") { player.finishSetEarly(at: index) }
        .frame(minHeight: 44)
    }
    Button("End workout") { confirmsEnd = true }
      .frame(minHeight: 44)
  }
}

private struct LiveRepCue: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.dynamicTypeSize) private var textSize
  @ScaledMetric(relativeTo: .largeTitle) private var repSize = 54.0

  let set: PlannedSet
  let frame: WorkoutRepFrame

  var body: some View {
    let isLifting = frame.phase == .lift

    VStack(alignment: .leading, spacing: 9) {
      directionHeader(isLifting: isLifting)
      ZStack(alignment: .leading) {
        Text(set.liftCue).hidden()
        Text(set.lowerCue).hidden()
        Text(frame.cue)
          .accessibilityAddTraits(.isHeader)
      }
      .font(WorkoutStyle.displayFont(size: 62))
      .lineLimit(textSize.isAccessibilitySize ? nil : 2)
      .minimumScaleFactor(0.68)
      .fixedSize(horizontal: false, vertical: true)

      VStack(alignment: .leading, spacing: 0) {
        Text(frame.side == nil ? "Rep" : "Rep per side")
          .font(.headline)
        Text("\(frame.rep) / \(set.reps)")
          .font(.system(size: repSize, weight: .black, design: .rounded).monospacedDigit())
          .lineLimit(1)
          .minimumScaleFactor(0.5)
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("Rep \(frame.rep) of \(set.reps)")

      if reduceMotion {
        Text("\((frame.phaseRemaining + 999) / 1_000) s")
          .font(.title3.weight(.semibold).monospacedDigit())
          .accessibilityLabel("Time left for this cue")
          .accessibilityValue(WorkoutTimeText.countdown(frame.phaseRemaining))
      }
    }
    .foregroundStyle(WorkoutStyle.paper)
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(18)
    .padding(.trailing, reduceMotion ? 0 : 30)
    .overlay(alignment: .trailing) {
      if !reduceMotion {
        paceMeter
          .frame(width: 22)
          .padding(18)
      }
    }
    .workoutHeroCard(color: WorkoutStyle.plum)
  }

  private func directionHeader(isLifting: Bool) -> some View {
    HStack(spacing: 12) {
      Image(systemName: isLifting ? "arrow.up" : "arrow.down")
        .font(.system(size: 32, weight: .black, design: .rounded))
        .frame(width: 54, height: 54)
        .foregroundStyle(WorkoutStyle.plum)
        .background(
          isLifting ? WorkoutStyle.mint : WorkoutStyle.lilac,
          in: RoundedRectangle(cornerRadius: 15)
        )
        .accessibilityHidden(true)
      if let side = frame.side {
        Text(side)
          .font(.largeTitle.weight(.bold))
      }
    }
  }

  private var paceMeter: some View {
    GeometryReader { track in
      ZStack(alignment: .bottom) {
        Capsule().fill(WorkoutStyle.paper.opacity(0.20))
        Rectangle()
          .fill(WorkoutStyle.mint)
          .frame(height: track.size.height * frame.fill)
      }
      .clipShape(Capsule())
    }
    .accessibilityHidden(true)
    .allowsHitTesting(false)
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
