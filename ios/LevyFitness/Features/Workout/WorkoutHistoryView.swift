import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct WorkoutHistoryView: View {
  @Environment(WorkoutBackup.self) private var backup
  @Environment(\.dismiss) private var dismiss
  @Query(sort: \WorkoutLogRecord.startedAt, order: .reverse) private var records: [WorkoutLogRecord]

  let store: WorkoutSetupStore

  var body: some View {
    NavigationStack {
      WorkoutPage {
        WorkoutHero(
          title: "The workout log", symbol: "book.closed.fill", color: WorkoutStyle.lilac)

        if records.isEmpty {
          Text("No workouts logged yet")
            .font(.headline)
            .foregroundStyle(.secondary)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .workoutCard()
        } else {
          LazyVStack(spacing: 10) {
            ForEach(records, id: \.workoutID) { record in
              if let workout = record.decodedWorkout() {
                NavigationLink {
                  WorkoutHistoryDetailView(record: record, store: store)
                } label: {
                  summary(for: workout, status: backup.status(for: record))
                }
                .buttonStyle(.plain)
              } else {
                WorkoutPanel(
                  title: "Workout details unavailable", symbol: "exclamationmark.circle",
                  color: WorkoutStyle.gold
                ) {
                  Text(record.startedAt.formatted(date: .abbreviated, time: .shortened))
                    .foregroundStyle(.secondary)
                }
              }
            }
          }
        }
      }
      .navigationTitle("History")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .primaryAction) {
          NavigationLink("Progress") { ExerciseProgressHistoryView(store: store) }
        }
        ToolbarItem(placement: .cancellationAction) {
          Button("Done") { dismiss() }
        }
      }
    }
    .tint(WorkoutStyle.link)
  }

  private func summary(for workout: LoggedWorkout, status: String) -> some View {
    let session = workout.session
    let exercises = session.plan.groups.map(\.name).joined(separator: " · ")
    let count = workout.performedSets
    return WorkoutLinkCard(
      symbol: session.plan.mode == .random ? "shuffle" : "list.number",
      color: session.plan.mode == .random ? WorkoutStyle.lilac : WorkoutStyle.mint
    ) {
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
      heading(for: workout)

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
      if editingRevision == nil, let revision = record.revision, let origin = backup.origin,
        record.isBackedUp(to: origin)
      {
        WorkoutExportButton(id: record.workoutID, revision: revision)
      }
    } bottom: {
      if editingRevision != nil {
        Button("Save corrections") {
          if let actuals { save(actuals, previous: workout.actuals) }
        }
        .buttonStyle(WorkoutActionStyle(accent: WorkoutStyle.lilac, symbol: "checkmark"))
        .disabled(actuals == nil)
      } else if !session.pacedSets.isEmpty {
        Button("Edit results") { editingRevision = record.revision }
          .buttonStyle(WorkoutActionStyle(accent: WorkoutStyle.lilac, symbol: "pencil"))
      }
    }
    .navigationTitle("Workout")
    .navigationBarTitleDisplayMode(.inline)
  }

  @ViewBuilder
  private func heading(for workout: LoggedWorkout) -> some View {
    let session = workout.session
    let groups = session.plan.groups.map(\.name).joined(separator: " · ")

    WorkoutHero(
      title: LocalizedStringKey(session.startedAt.formatted(date: .abbreviated, time: .shortened)),
      subtitle: LocalizedStringKey(groups), symbol: "checkmark.seal.fill", color: WorkoutStyle.lilac
    )

    WorkoutMetrics {
      WorkoutMetric(
        value: String(workout.performedSets), title: "Sets performed", symbol: "square.stack",
        color: WorkoutStyle.mint)
      WorkoutMetric(
        value: WorkoutTimeText.elapsed(session.elapsedMilliseconds), title: "Elapsed time",
        symbol: "clock", color: WorkoutStyle.peach)
    }

    VStack(alignment: .leading, spacing: 6) {
      Label(
        session.plan.mode.title,
        systemImage: session.plan.mode == .random ? "shuffle" : "list.number")
      if session.endedEarly {
        Label("Ended early", systemImage: "flag")
      }
      Label(backup.status(for: record), systemImage: "externaldrive")
      if editingRevision != nil {
        Button("Cancel edits", action: finishEditing).frame(minHeight: 44)
      }
    }
    .font(.subheadline)
    .foregroundStyle(.secondary)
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

private struct WorkoutExportButton: View {
  @Environment(WorkoutBackup.self) private var backup
  @State private var isLoading = false
  @State private var isExporting = false
  @State private var document: WorkoutExportDocument?
  @State private var issue: String?

  let id: UUID
  let revision: Int

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Button(action: prepareExport) {
        Label("Export workout JSON", systemImage: "square.and.arrow.up")
          .frame(minHeight: 44)
      }
      .disabled(isLoading || isExporting)
      if isLoading { ProgressView("Preparing export") }
      if let issue {
        Label(issue, systemImage: "exclamationmark.circle")
          .font(.subheadline)
          .foregroundStyle(.secondary)
      }
    }
    .fileExporter(
      isPresented: $isExporting, document: document, contentType: .json,
      defaultFilename: "levy-fitness-\(id.uuidString.lowercased())-r\(revision)"
    ) { result in
      if case .failure = result { issue = "Couldn’t save the workout export." }
    }
  }

  private func prepareExport() {
    isLoading = true
    issue = nil
    Task {
      defer { isLoading = false }
      do {
        document = WorkoutExportDocument(
          data: try await backup.exportWorkout(id: id, revision: revision))
        isExporting = true
      } catch BackupError.unauthorized {
        issue = BackupError.unauthorized.localizedDescription
      } catch BackupError.conflict {
        issue = "The backed-up revision changed. Check Backup settings before exporting again."
      } catch {
        issue =
          "Couldn’t download the workout export. Try again when your backup service is available."
      }
    }
  }
}

private struct WorkoutExportDocument: FileDocument {
  static let readableContentTypes: [UTType] = [.json]
  let data: Data

  init(data: Data) {
    self.data = data
  }

  init(configuration: ReadConfiguration) throws {
    guard let data = configuration.file.regularFileContents else {
      throw CocoaError(.fileReadCorruptFile)
    }
    self.data = data
  }

  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: data)
  }
}
