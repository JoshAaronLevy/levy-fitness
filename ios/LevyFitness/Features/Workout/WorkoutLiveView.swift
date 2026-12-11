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
    case .equipmentSetup:
      playbackPage { equipmentSetup(at: elapsed) }
    case .warmUp(let index):
      playbackPage { warmUp(at: elapsed, index: index) }
    case .firstSetReady:
      playbackPage { firstSetReady(at: elapsed) }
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

  private func equipmentSetup(at elapsed: Int) -> some View {
    let first = player.queue[0]
    let duration = WorkoutTiming.preparationCountdownMilliseconds
    let remaining = duration - elapsed
    let instruction =
      first.set.loadBasis == .bodyweight
      ? first.set.loadLabel(locale: locale) : first.instruction.label(locale: locale)

    return VStack(spacing: 9) {
      Text("First lift")
        .font(.headline)
      Text(first.set.exerciseName)
        .font(WorkoutStyle.displayFont(size: 45))
        .accessibilityAddTraits(.isHeader)
      Text(instruction)
        .font(.title2.weight(.semibold))
      countdown(remaining, label: "Time left to set up the first lift")
      if !reduceMotion {
        countdownTrack(remaining: remaining, duration: duration)
      }
    }
    .multilineTextAlignment(.center)
    .frame(maxWidth: .infinity)
    .padding(18)
    .foregroundStyle(WorkoutStyle.plum)
    .workoutHeroCard(color: first.set.group.workoutColor)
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

      nextLift("First lift", entry: player.queue[0], showsSetup: true)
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
        Text(liveWeightLabel(set))
          .font(.title.weight(.bold).monospacedDigit())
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

    return VStack(spacing: 14) {
      transitionCountdown(
        isFinalCountdown ? "Get ready" : "Rest", label: "Rest time remaining",
        remaining: remaining, duration: session.plan.timing.restMilliseconds,
        emphasized: isFinalCountdown)
      nextLift("Next lift", entry: player.queue[next])
    }
  }

  private func firstSetReady(at elapsed: Int) -> some View {
    let duration = WorkoutTiming.preparationCountdownMilliseconds

    return VStack(spacing: 14) {
      transitionCountdown(
        "Get Ready!", label: "Time until the first lift", remaining: duration - elapsed,
        duration: duration, emphasized: true)
      nextLift("First lift", entry: player.queue[0], showsSetup: true)
    }
  }

  private func transitionCountdown(
    _ title: LocalizedStringKey, label: LocalizedStringKey, remaining: Int, duration: Int,
    emphasized: Bool
  ) -> some View {
    let millisecondsIntoSecond = (1_000 - remaining % 1_000) % 1_000
    let pulseProgress = min(1, Double(millisecondsIntoSecond) / 320)
    let pulse =
      emphasized && remaining > 0 && player.isRunning && !reduceMotion
      ? 1 + 0.06 * sin(.pi * pulseProgress) : 1

    return VStack(spacing: 10) {
      Text(title)
        .font(WorkoutStyle.displayFont(size: 48))
        .accessibilityAddTraits(.isHeader)
      countdown(remaining, label: label)
        .scaleEffect(pulse)
        .frame(maxWidth: .infinity)
        .background(
          emphasized ? WorkoutStyle.gold : WorkoutStyle.paper,
          in: RoundedRectangle(cornerRadius: 18))
      if !reduceMotion {
        countdownTrack(remaining: remaining, duration: duration)
      }
    }
    .padding(18)
    .foregroundStyle(WorkoutStyle.plum)
    .workoutHeroCard(color: WorkoutStyle.lilac)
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

  private func liveWeightLabel(_ set: PlannedSet) -> String {
    guard let weight = set.loadHundredths else { return "Bodyweight" }
    return "\(DumbbellRange.display(weight, locale: locale)) lbs"
  }

  private func nextLift(
    _ title: LocalizedStringKey, entry: WorkoutPlan.PreviewSet, showsSetup: Bool = false
  ) -> some View {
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
      if showsSetup {
        Text(set.loadLabel(locale: locale))
          .font(.title2.weight(.bold))
        Text(set.counting.repLabel(set.reps))
          .font(.title3.weight(.semibold))
      } else {
        let weight = liveWeightLabel(set)
        let reps = set.reps == 1 ? "1 rep" : "\(set.reps) reps"
        Text("\(weight)  |  \(reps)")
          .font(.title.weight(.bold).monospacedDigit())
          .lineLimit(textSize.isAccessibilitySize ? nil : 1)
          .minimumScaleFactor(0.65)
          .accessibilityLabel("\(weight), \(set.counting.repLabel(set.reps))")
      }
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
        if session.phase.canSkipWarmUps {
          Button("Skip warm-ups", action: player.skipWarmUps)
            .buttonStyle(WorkoutActionStyle(accent: WorkoutStyle.mint, symbol: "forward.end.fill"))
            .accessibilityHint("Starts the 15-second Get Ready countdown")
            .disabled(!player.isRunning)
        } else if case .rest = session.phase {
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
  @ScaledMetric(relativeTo: .largeTitle) private var repSize = 54.0

  let set: PlannedSet
  let frame: WorkoutRepFrame

  private var direction: LocalizedStringKey { frame.phase == .lift ? "Up" : "Down" }

  private var cue: LocalizedStringKey {
    switch frame.side {
    case .left: "Left"
    case .right: "Right"
    case nil: direction
    }
  }

  var body: some View {
    let fill = reduceMotion ? 1 : frame.fill

    VStack(spacing: 8) {
      Text(cue)
        .font(WorkoutStyle.displayFont(size: 62))
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .accessibilityAddTraits(.isHeader)
        .accessibilityLabel(
          frame.side == nil ? Text(cue) : Text("\(Text(cue)), \(Text(direction))"))

      Text("\(frame.rep) / \(set.reps)")
        .font(.system(size: repSize, weight: .black, design: .rounded).monospacedDigit())
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .accessibilityLabel("Rep \(frame.rep) of \(set.reps)")

      if reduceMotion {
        let seconds = (frame.phaseRemaining + 999) / 1_000
        let countdown = Text("\(seconds) s")
        (frame.side == nil ? countdown : Text("\(Text(direction)) · \(countdown)"))
          .font(.title3.weight(.semibold).monospacedDigit())
          .accessibilityLabel("Time left for this cue")
          .accessibilityValue(WorkoutTimeText.countdown(frame.phaseRemaining))
      }
    }
    .foregroundStyle(WorkoutStyle.paper)
    .multilineTextAlignment(.center)
    .frame(maxWidth: .infinity)
    .padding(.horizontal, 50)
    .padding(.vertical, 18)
    .frame(minHeight: 296)
    .overlay {
      HStack {
        paceMeter(fill: frame.side == .right ? 0 : fill)
        Spacer(minLength: 0)
        paceMeter(fill: frame.side == .left ? 0 : fill)
      }
      .padding(18)
      .accessibilityHidden(true)
      .allowsHitTesting(false)
    }
    .workoutHeroCard(color: WorkoutStyle.plum)
  }

  private func paceMeter(fill: Double) -> some View {
    GeometryReader { track in
      ZStack(alignment: .bottom) {
        Capsule().fill(WorkoutStyle.paper.opacity(0.20))
        Rectangle()
          .fill(WorkoutStyle.mint)
          .frame(height: track.size.height * fill)
      }
      .clipShape(Capsule())
    }
    .frame(width: 22)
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
