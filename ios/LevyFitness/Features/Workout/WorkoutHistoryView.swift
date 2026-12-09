import Foundation
import SwiftData
import SwiftUI

struct WorkoutHistoryView: View {
  @Environment(WorkoutBackup.self) private var backup
  @Environment(\.dismiss) private var dismiss
  @Query(sort: \WorkoutLogRecord.startedAt, order: .reverse) private var records: [WorkoutLogRecord]

  let store: WorkoutSetupStore

  var body: some View {
    NavigationStack {
      Group {
        if records.isEmpty {
          ContentUnavailableView("No workouts logged yet", systemImage: "clock.arrow.circlepath")
        } else {
          List(records, id: \.workoutID) { record in
            if let workout = record.decodedWorkout() {
              NavigationLink {
                WorkoutHistoryDetailView(record: record, store: store)
              } label: {
                summary(for: workout, status: backup.status(for: record))
              }
            } else {
              VStack(alignment: .leading, spacing: 4) {
                Text(record.startedAt.formatted(date: .abbreviated, time: .shortened))
                  .font(.headline)
                Text("Workout details unavailable")
                  .font(.subheadline)
                  .foregroundStyle(.secondary)
              }
            }
          }
        }
      }
      .navigationTitle("History")
      .toolbar {
        ToolbarItem(placement: .primaryAction) {
          NavigationLink("Progress") { ExerciseProgressHistoryView(store: store) }
        }
        ToolbarItem(placement: .cancellationAction) {
          Button("Done") { dismiss() }
        }
      }
    }
  }

  private func summary(for workout: LoggedWorkout, status: String) -> some View {
    let session = workout.session
    let exercises = session.plan.groups.map(\.name).joined(separator: " · ")
    let count = workout.performedSets
    return VStack(alignment: .leading, spacing: 4) {
      Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
        .font(.headline)
      Text(exercises).font(.subheadline)
      Text(
        "\(session.plan.mode.title) · \(count) \(count == 1 ? "set" : "sets") performed · \(WorkoutTimeText.elapsed(session.elapsedMilliseconds)) elapsed"
      )
      .font(.subheadline.monospacedDigit())
      .foregroundStyle(.secondary)
      Text(status).font(.caption).foregroundStyle(.secondary)
    }
    .padding(.vertical, 4)
  }
}

private struct WorkoutHistoryDetailView: View {
  @Environment(WorkoutBackup.self) private var backup
  @Environment(\.locale) private var locale
  @State private var edits: [PlannedSet.ID: WorkoutResultEdit] = [:]
  @State private var editingRevision: Int?
  @State private var couldNotSave = false

  let record: WorkoutLogRecord
  let store: WorkoutSetupStore

  var body: some View {
    if let workout = record.decodedWorkout() {
      detail(for: workout)
    } else {
      ContentUnavailableView("Workout details unavailable", systemImage: "exclamationmark.circle")
    }
  }

  private func detail(for workout: LoggedWorkout) -> some View {
    let session = workout.session
    let rows = WorkoutResultRow.makeRows(session: session, actuals: workout.actuals, edits: edits)
    let actuals = WorkoutResultRow.resolve(rows, locale: locale)

    return WorkoutSetupPage {
      heading(for: session)

      if couldNotSave {
        Label(
          "Couldn’t save corrections. Your edits are still here.",
          systemImage: "exclamationmark.circle"
        )
        .font(.subheadline)
      }

      if editingRevision != nil {
        WorkoutResultGroups(rows: rows) { id, change in edit(id, with: change) }
      } else {
        WorkoutResultGroups(rows: rows)
      }
      WorkoutTimesView(session: session)
    } bottom: {
      if editingRevision != nil {
        Button("Save corrections") {
          if let actuals { save(actuals, previous: workout.actuals) }
        }
        .buttonStyle(WorkoutActionStyle())
        .disabled(actuals == nil)
      } else if !session.pacedSets.isEmpty {
        Button("Edit results") { editingRevision = record.revision }
          .buttonStyle(WorkoutActionStyle())
      }
    }
    .navigationTitle("Workout")
    .navigationBarTitleDisplayMode(.inline)
  }

  private func heading(for session: WorkoutSession) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
        .font(WorkoutStyle.headingFont)
        .accessibilityAddTraits(.isHeader)
      Text(session.plan.groups.map(\.name).joined(separator: " · "))
        .font(.headline)
      Text(
        "\(session.plan.mode.title) · \(WorkoutTimeText.elapsed(session.elapsedMilliseconds)) elapsed"
      )
      .font(.subheadline.monospacedDigit())
      .foregroundStyle(.secondary)
      if session.endedEarly {
        Text("Ended early").foregroundStyle(.secondary)
      }
      Text(backup.status(for: record))
        .font(.subheadline)
        .foregroundStyle(.secondary)
      if editingRevision != nil {
        Button("Cancel edits", action: finishEditing).frame(minHeight: 44)
      }
    }
  }

  private func edit(_ id: PlannedSet.ID, with change: (inout WorkoutResultEdit) -> Void) {
    change(&edits[id, default: WorkoutResultEdit()])
  }

  private func save(
    _ actuals: [PlannedSet.ID: WorkoutSetActual], previous: [PlannedSet.ID: WorkoutSetActual]
  ) {
    guard let revision = editingRevision else { return }
    do {
      if actuals != previous { try store.correct(record, revision: revision, actuals: actuals) }
      finishEditing()
    } catch {
      couldNotSave = true
    }
  }

  private func finishEditing() {
    editingRevision = nil
    edits = [:]
    couldNotSave = false
  }
}
