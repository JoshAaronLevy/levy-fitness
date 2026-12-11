import SwiftUI

struct EquipmentTodayView: View {
  @Environment(\.dismiss) private var dismiss
  let store: WorkoutSetupStore

  var body: some View {
    NavigationStack {
      WorkoutPage {
        WorkoutHero(
          title: "Equipment today", symbol: "shippingbox.fill", color: WorkoutStyle.mint)
        SetupSaveNotice(store: store)

        WorkoutPanel(title: "Room", symbol: "house.fill", color: WorkoutStyle.lilac) {
          Picker(
            "Room",
            selection: Binding(
              get: { store.setup.draft.room },
              set: { room in store.update { $0.selectRoom(room) } }
            )
          ) {
            ForEach(EquipmentRoom.allCases) { room in
              Text(room.name).tag(room)
            }
          }
          .pickerStyle(.menu)
          .frame(minHeight: 44)
          Divider()
          NavigationLink {
            StudyPresetView(store: store)
          } label: {
            HStack {
              Text("Edit Study preset")
              Spacer()
              Image(systemName: "chevron.right").accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
          }
        }

        WorkoutPanel(
          title: "Available for this workout", symbol: "dumbbell.fill", color: WorkoutStyle.gold
        ) {
          ForEach(Equipment.allCases.filter { store.setup.ownedEquipment.contains($0) }) { item in
            Toggle(
              item.name,
              isOn: Binding(
                get: { store.setup.draft.equipment.contains(item) },
                set: { isAvailable in
                  store.update {
                    if isAvailable {
                      $0.draft.equipment.insert(item)
                    } else {
                      $0.draft.equipment.remove(item)
                    }
                  }
                }
              )
            )
            .frame(minHeight: 44)
          }

          if store.setup.draft.equipment != store.setup.preset(for: store.setup.draft.room) {
            Divider()
            Button("Reset to room preset") { store.update { $0.restorePreset() } }
              .frame(minHeight: 44)
          }
        }
      }
      .navigationTitle("Equipment today")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
        }
      }
    }
    .tint(WorkoutStyle.link)
  }
}

private struct StudyPresetView: View {
  @Environment(WorkoutBackup.self) private var backup
  @Environment(\.dismiss) private var dismiss
  @State private var equipment: Set<Equipment>

  let store: WorkoutSetupStore

  init(store: WorkoutSetupStore) {
    self.store = store
    _equipment = State(initialValue: store.setup.preset(for: .study))
  }

  var body: some View {
    WorkoutSetupPage {
      WorkoutHero(
        title: "Study preset", subtitle: "New Study workouts start with this equipment.",
        symbol: "house.fill", color: WorkoutStyle.lilac)
      WorkoutPanel(title: "Equipment", symbol: "dumbbell.fill", color: WorkoutStyle.mint) {
        ForEach(Equipment.allCases.filter { store.setup.ownedEquipment.contains($0) }) { item in
          Toggle(
            item.name,
            isOn: Binding(
              get: { equipment.contains(item) },
              set: { isAvailable in
                if isAvailable {
                  equipment.insert(item)
                } else {
                  equipment.remove(item)
                }
              }
            )
          )
          .frame(minHeight: 44)
        }
      }
    } bottom: {
      Button("Save preset") {
        store.update { $0.saveStudyPreset(equipment) }
        if !store.showsSaveError { backup.requestUpload() }
        dismiss()
      }
      .buttonStyle(WorkoutActionStyle(accent: WorkoutStyle.lilac, symbol: "checkmark"))
    }
    .navigationTitle("Study preset")
    .navigationBarTitleDisplayMode(.inline)
  }
}
