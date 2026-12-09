import SwiftData
import SwiftUI
import UIKit

@main
struct LevyFitnessApp: App {
  @State private var store: WorkoutSetupStore?
  @State private var player: WorkoutPlayer?
  @State private var backup: WorkoutBackup?
  @State private var startupError: StartupError?

  var body: some Scene {
    WindowGroup {
      Group {
        if let store, let player, let backup {
          WorkoutHomeView(store: store, player: player, backup: backup)
            .modelContainer(store.container)
            .environment(player)
            .environment(backup)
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
    let warmUps: WarmUpCatalog
    do {
      catalog = try ExerciseCatalog.bundled()
      warmUps = try WarmUpCatalog.bundled()
    } catch {
      startupError = .catalog
      return
    }

    do {
      let container = try ModelContainer(
        for: EquipmentProfile.self, WorkoutSetupRecord.self, SubmittedWorkoutSet.self,
        WorkoutLogRecord.self)
      container.mainContext.autosaveEnabled = false
      let store = try WorkoutSetupStore(container: container, catalog: catalog)
      let backup = WorkoutBackup(store: store)
      store.workoutDidChange = { [weak backup] in backup?.requestUpload() }
      player = WorkoutPlayer(store: store, warmUps: warmUps)
      self.backup = backup
      self.store = store
      startupError = nil
    } catch {
      startupError = .storage
    }
  }

  private enum StartupError {
    case catalog, storage

    var title: String {
      switch self {
      case .catalog: "Couldn’t load the workout library"
      case .storage: "Couldn’t open local storage"
      }
    }
  }
}

private struct WorkoutHomeView: View {
  @Environment(\.scenePhase) private var scenePhase
  let store: WorkoutSetupStore
  let player: WorkoutPlayer
  let backup: WorkoutBackup

  var body: some View {
    Group {
      if let session = player.session, !player.reviewDeferred {
        if session.phase == .review {
          WorkoutReviewView(session: session, player: player, store: store)
        } else {
          WorkoutLiveView(session: session, player: player)
        }
      } else {
        WorkoutView(store: store)
      }
    }
    .onChange(of: scenePhase, initial: true) { _, phase in
      player.setSceneActive(phase == .active)
      UIApplication.shared.isIdleTimerDisabled = player.isRunning
      if phase == .active { backup.requestUpload() }
    }
    .onChange(of: player.isRunning) { _, running in
      UIApplication.shared.isIdleTimerDisabled = running
    }
    .onDisappear {
      UIApplication.shared.isIdleTimerDisabled = false
    }
    .task(id: player.runID) {
      if let token = player.runID {
        await player.runClock(for: token)
      }
    }
  }
}
