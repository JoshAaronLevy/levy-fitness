import SwiftUI

struct EquipmentTodayView: View {
  @Environment(\.dismiss) private var dismiss
  let store: WorkoutSetupStore

  var body: some View {
    NavigationStack {
      Form {
        if store.showsSaveError {
          SetupSaveNotice(store: store)
        }

        Section {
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

          NavigationLink("Edit Study preset") {
            StudyPresetView(store: store)
          }
        }

        Section {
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
              ))
          }

          if store.setup.draft.equipment != store.setup.preset(for: store.setup.draft.room) {
            Button("Reset to room preset") { store.update { $0.restorePreset() } }
          }
        } header: {
          Text("Available for this workout")
        } footer: {
          Text("These switches apply to this workout.")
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
    Form {
      Section {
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
            ))
        }
      } footer: {
        Text("New Study workouts start with this equipment.")
      }
    }
    .navigationTitle("Study preset")
    .toolbar {
      ToolbarItem(placement: .confirmationAction) {
        Button("Save") {
          store.update { $0.saveStudyPreset(equipment) }
          if !store.showsSaveError { backup.requestUpload() }
          dismiss()
        }
      }
    }
  }
}
