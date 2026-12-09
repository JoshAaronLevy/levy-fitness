import SwiftData
import SwiftUI

@main
struct LevyFitnessApp: App {
  @State private var store: WorkoutSetupStore?
  @State private var startupError: StartupError?

  var body: some Scene {
    WindowGroup {
      Group {
        if let store {
          WorkoutView(store: store)
            .modelContainer(store.container)
        } else if let startupError {
          ContentUnavailableView {
            Label(startupError.title, systemImage: "exclamationmark.circle")
          } actions: {
            Button("Try again", action: openWorkout)
              .buttonStyle(.borderedProminent)
          }
        } else {
          ProgressView("Opening Levy Fitness")
        }
      }
      .task {
        if store == nil && startupError == nil {
          openWorkout()
        }
      }
    }
  }

  private func openWorkout() {
    let catalog: ExerciseCatalog
    do {
      catalog = try ExerciseCatalog.bundled()
    } catch {
      startupError = .catalog
      return
    }

    do {
      let container = try ModelContainer(for: EquipmentProfile.self, WorkoutSetupRecord.self)
      container.mainContext.autosaveEnabled = false
      store = try WorkoutSetupStore(container: container, catalog: catalog)
      startupError = nil
    } catch {
      startupError = .storage
    }
  }

  private enum StartupError {
    case catalog, storage

    var title: String {
      switch self {
      case .catalog: "Couldn’t load the exercise catalog"
      case .storage: "Couldn’t open local storage"
      }
    }
  }
}
