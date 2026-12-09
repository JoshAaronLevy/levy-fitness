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

    Group {
      if exercises.isEmpty {
        ContentUnavailableView(
          "No exercise progress yet", systemImage: "chart.line.uptrend.xyaxis",
          description: Text("Log your first workout to establish your baseline."))
      } else {
        List(exercises, id: \.key) { progress in
          NavigationLink {
            ExerciseProgressDetailView(progress: progress, calendar: calendar)
          } label: {
            VStack(alignment: .leading, spacing: 4) {
              Text(progress.name).font(.headline)
              if let level = progress.level, let period = progress.period {
                let load = progress.key.basis.label(weight: period.weight, locale: locale)
                Text("Level \(level) · \(load)")
                  .font(.subheadline)
                  .foregroundStyle(.secondary)
              }
            }
            .padding(.vertical, 4)
          }
        }
      }
    }
    .navigationTitle("Exercise progress")
  }
}

private struct ExerciseProgressDetailView: View {
  @Environment(\.locale) private var locale
  let progress: ExerciseProgression
  let calendar: Calendar

  var body: some View {
    List {
      Section {
        if let level = progress.level { LabeledContent("Level", value: String(level)) }
        if let period = progress.period {
          LabeledContent(
            "Last load", value: progress.key.basis.label(weight: period.weight, locale: locale))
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

      Section("Logged sets") {
        ForEach(progress.attempts.reversed()) { attempt in
          VStack(alignment: .leading, spacing: 6) {
            Text(day(attempt.date)).font(.headline)
            ForEach(attempt.sets) { result in
              let actual = ProgressionLabels.result(
                result.actual, basis: progress.key.basis, locale: locale)
              Text("Set \(result.id.occurrence) · \(actual)")
                .font(.subheadline)
            }
          }
          .padding(.vertical, 4)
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
