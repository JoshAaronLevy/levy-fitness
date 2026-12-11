import SwiftData
import SwiftUI

struct EquipmentSettingsView: View {
  @Environment(WorkoutBackup.self) private var backup
  @Environment(\.dismiss) private var dismiss
  @Environment(\.locale) private var locale
  @Environment(\.modelContext) private var modelContext

  @Query private var profiles: [EquipmentProfile]
  @State private var lightest = ""
  @State private var heaviest = ""
  @State private var showsSaveError = false
  @State private var validationMessage: String?

  var body: some View {
    NavigationStack {
      WorkoutSetupPage {
        WorkoutHero(
          title: "Dumbbell weights",
          subtitle: "Enter the dial limits for one dumbbell. The dial advances in 5 lb steps.",
          symbol: "dial.high.fill", color: WorkoutStyle.gold)

        weightRow("Lightest", value: $lightest, accessibilityLabel: "Lightest weight in pounds")
        weightRow("Heaviest", value: $heaviest, accessibilityLabel: "Heaviest weight in pounds")

        if let validationMessage {
          Label(validationMessage, systemImage: "exclamationmark.circle")
            .font(.subheadline)
            .foregroundStyle(.red)
        }
        NavigationLink {
          BackupSettingsView()
        } label: {
          WorkoutRow(title: "Backup") {
            Image(systemName: "chevron.right")
              .foregroundStyle(.secondary)
              .accessibilityHidden(true)
          }
        }
        .buttonStyle(.plain)
      } bottom: {
        Button("Save weights", action: saveWeights)
          .buttonStyle(WorkoutActionStyle(accent: WorkoutStyle.gold, symbol: "checkmark"))
      }
      .navigationTitle("Settings")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
      }
    }
    .tint(WorkoutStyle.link)
    .onAppear {
      lightest = DumbbellRange.display(profiles.first?.lightestDumbbellHundredths, locale: locale)
      heaviest = DumbbellRange.display(profiles.first?.heaviestDumbbellHundredths, locale: locale)
    }
    .alert("Couldn’t save weights", isPresented: $showsSaveError) {
      Button("Try again", action: saveWeights)
      Button("Keep editing", role: .cancel) {}
    } message: {
      Text("Your entries are still here. Try saving again.")
    }
  }

  private func weightRow(
    _ title: LocalizedStringKey,
    value: Binding<String>,
    accessibilityLabel: LocalizedStringKey
  ) -> some View {
    WorkoutRow(title: title) {
      HStack(spacing: 8) {
        TextField("0", text: value)
          .keyboardType(.decimalPad)
          .font(WorkoutStyle.numberFont)
          .multilineTextAlignment(.trailing)
          .accessibilityLabel(Text(accessibilityLabel))

        Text("lb")
          .foregroundStyle(.secondary)
          .accessibilityHidden(true)
      }
    }
  }

  private func saveWeights() {
    let range: DumbbellRange
    do {
      range = try DumbbellRange(lightest: lightest, heaviest: heaviest, locale: locale)
    } catch {
      validationMessage = error.localizedDescription
      return
    }
    validationMessage = nil

    if let profile = profiles.first {
      profile.setDumbbellRange(range)
    } else {
      modelContext.insert(EquipmentProfile(range: range))
    }

    do {
      try modelContext.save()
      backup.requestUpload()
      dismiss()
    } catch {
      modelContext.rollback()
      showsSaveError = true
    }
  }
}
