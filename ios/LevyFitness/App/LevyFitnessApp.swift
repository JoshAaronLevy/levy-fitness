import SwiftData
import SwiftUI

@main
struct LevyFitnessApp: App {
  @State private var container: ModelContainer?
  @State private var couldNotOpenStore = false

  var body: some Scene {
    WindowGroup {
      Group {
        if let container {
          WorkoutView()
            .modelContainer(container)
        } else if couldNotOpenStore {
          ContentUnavailableView {
            Label("Couldn’t open local storage", systemImage: "externaldrive.badge.exclamationmark")
          } description: {
            Text("Your dumbbell settings will be available when local storage opens.")
          } actions: {
            Button("Try again", action: openStore)
              .buttonStyle(.borderedProminent)
          }
        } else {
          ProgressView("Opening Levy Fitness")
        }
      }
      .task {
        if container == nil && !couldNotOpenStore {
          openStore()
        }
      }
    }
  }

  private func openStore() {
    do {
      let store = try ModelContainer(for: EquipmentProfile.self)
      store.mainContext.autosaveEnabled = false
      container = store
      couldNotOpenStore = false
    } catch {
      couldNotOpenStore = true
    }
  }
}
