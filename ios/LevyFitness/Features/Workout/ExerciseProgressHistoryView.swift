import SwiftData
import SwiftUI

struct ExerciseProgressHistoryView: View {
  @Environment(\.locale) private var locale
  @Query private var records: [WorkoutLogRecord]
  let store: WorkoutSetupStore

  var body: some View {
    let calendar = store.setup.progressionCalendar
    let history = ProgressionHistory(
      workouts: records.compactMap { $0.decodedWorkout() }, calendar: calendar)
    let exercises = history.exercises.values.filter { $0.level != nil }.sorted {
      if $0.name == $1.name { return $0.key.basis.rawValue < $1.key.basis.rawValue }
      return $0.name < $1.name
    }

    WorkoutPage {
      WorkoutHero(
        title: "Exercise progress", symbol: "chart.line.uptrend.xyaxis", color: WorkoutStyle.mint)

      if exercises.isEmpty {
        WorkoutPanel(
          title: "No exercise progress yet", symbol: "dumbbell.fill", color: WorkoutStyle.lilac
        ) {
          Text("Log your first workout to establish your baseline.")
            .foregroundStyle(.secondary)
        }
      } else {
        LazyVStack(spacing: 10) {
          ForEach(exercises, id: \.key) { progress in
            NavigationLink {
              ExerciseProgressDetailView(progress: progress, calendar: calendar)
            } label: {
              WorkoutLinkCard(symbol: "star.fill", color: WorkoutStyle.gold) {
                Text(progress.name).font(.headline)
                if let level = progress.level, let period = progress.period {
                  let load = progress.key.basis.label(weight: period.weight, locale: locale)
                  Text("Level \(level) · \(load)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
              }
            }
            .buttonStyle(.plain)
          }
        }
      }
    }
    .navigationTitle("Exercise progress")
    .navigationBarTitleDisplayMode(.inline)
  }
}

private struct ExerciseProgressDetailView: View {
  @Environment(\.locale) private var locale
  let progress: ExerciseProgression
  let calendar: Calendar

  var body: some View {
    WorkoutPage {
      WorkoutHero(
        title: LocalizedStringKey(progress.name), symbol: "star.fill", color: WorkoutStyle.gold)

      WorkoutMetrics {
        if let level = progress.level {
          WorkoutMetric(
            value: String(level), title: "Level", symbol: "star.fill", color: WorkoutStyle.lilac)
        }
        if let period = progress.period {
          WorkoutMetric(
            value: progress.key.basis.label(weight: period.weight, locale: locale),
            title: "Last load", symbol: "dumbbell.fill", color: WorkoutStyle.mint)
        }
      }

      WorkoutPanel(title: "Milestones", symbol: "flag.fill", color: WorkoutStyle.peach) {
        if let period = progress.period {
          LabeledContent(
            "Time at this load",
            value: ProgressionLabels.timeAtLoad(since: period.since, now: .now, calendar: calendar))
          LabeledContent("Last used", value: day(period.lastUsed))
        }
        if let rung = progress.currentMilestone {
          LabeledContent("Rep milestone", value: ProgressionLabels.targets(rung))
        }
        LabeledContent("Last improvement", value: progress.lastGain.map(day) ?? "Baseline")
        if let date = progress.nextCheckIn {
          LabeledContent(Date.now >= date ? "Check-in due" : "Next check-in", value: day(date))
        }
      }

      Text("Logged sets")
        .font(.title3.weight(.bold))
        .accessibilityAddTraits(.isHeader)
      LazyVStack(alignment: .leading, spacing: 10) {
        ForEach(progress.attempts.reversed()) { attempt in
          VStack(alignment: .leading, spacing: 8) {
            Text(day(attempt.date)).font(.headline)
            ForEach(attempt.sets) { result in
              let actual = ProgressionLabels.result(
                result.actual, basis: progress.key.basis, locale: locale)
              Text("Set \(result.id.occurrence) · \(actual)")
                .font(.subheadline)
            }
          }
          .padding(16)
          .frame(maxWidth: .infinity, alignment: .leading)
          .workoutCard()
        }
      }
    }
    .navigationTitle(progress.name)
    .navigationBarTitleDisplayMode(.inline)
  }

  private func day(_ date: Date) -> String {
    ProgressionLabels.day(date, calendar: calendar, locale: locale)
  }
}
