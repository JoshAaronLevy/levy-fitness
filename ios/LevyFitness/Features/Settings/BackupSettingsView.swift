import SwiftData
import SwiftUI

struct BackupSettingsView: View {
  @Environment(WorkoutBackup.self) private var backup
  @Query private var workouts: [WorkoutLogRecord]
  @State private var address = ""
  @State private var token = ""
  @State private var includeEquipment = false
  @State private var connectionError: String?

  var body: some View {
    Form {
      Section("Render connection") {
        TextField("HTTPS address", text: $address)
          .keyboardType(.URL)
          .textContentType(.URL)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
        SecureField("Personal backup token", text: $token)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
        Button("Save connection", action: connect)
          .disabled(address.isEmpty || token.isEmpty)
        if let connectionError {
          Text(connectionError).foregroundStyle(.red)
        }
      }
      .disabled(backup.isBusy)

      Section("Backup status") {
        if let origin = backup.origin {
          let logs = workouts.filter { $0.revision != nil }
          let pending = logs.filter { !$0.isBackedUp(to: origin) }.count
          LabeledContent("Backed up", value: String(logs.count - pending))
          LabeledContent("Waiting to upload", value: String(pending))
          if backup.isBusy { ProgressView("Contacting Render") }
          if let message = backup.message { Text(message) }
          if let issue = backup.issue {
            Label(issue, systemImage: "exclamationmark.circle")
              .foregroundStyle(.secondary)
          }
          if backup.awaitingRestoreChoice {
            Text("Restoring to this phone? Restore your workouts before starting a new backup.")
              .font(.subheadline)
              .foregroundStyle(.secondary)
          }
          Button(backup.awaitingRestoreChoice ? "Start backup on this iPhone" : "Sync now") {
            backup.syncNow()
          }
          .disabled(backup.isBusy)
        } else {
          Text("On this iPhone")
        }
      }

      if backup.origin != nil {
        Section("Restore") {
          Toggle("Restore equipment settings", isOn: $includeEquipment)
          Button("Restore saved workouts") { backup.restore(includeEquipment: includeEquipment) }
        }
        .disabled(backup.isBusy)

        Section {
          Button("Disconnect backup", role: .destructive, action: disconnect)
            .disabled(backup.isBusy)
        }
      }
    }
    .navigationTitle("Backup")
    .navigationBarTitleDisplayMode(.inline)
    .onAppear { address = backup.origin ?? "" }
  }

  private func connect() {
    do {
      try backup.connect(address: address, token: token)
      address = backup.origin ?? address
      token = ""
      connectionError = nil
    } catch {
      connectionError = error.localizedDescription
    }
  }

  private func disconnect() {
    do {
      try backup.disconnect()
      address = ""
      token = ""
      connectionError = nil
    } catch {
      connectionError = error.localizedDescription
    }
  }
}
