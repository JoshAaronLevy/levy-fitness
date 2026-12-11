import Foundation
import Observation

@Observable
@MainActor
final class WorkoutBackup {
  private struct Settings: Codable {
    let origin: String
    var awaitingRestoreChoice: Bool
    var profileRevision = 0
    var profileBaseline: BackupProfile?
    var pendingProfile: BackupProfile?
  }

  private enum Operation { case upload, restore }

  private static let settingsKey = "workout-backup-settings"

  private let store: WorkoutSetupStore
  private var settings: Settings?
  private var operation: Operation?
  @ObservationIgnored private var needsAnotherUpload = false

  private(set) var message: String?
  private(set) var issue: String?

  var origin: String? { settings?.origin }
  var isBusy: Bool { operation != nil }
  var awaitingRestoreChoice: Bool { settings?.awaitingRestoreChoice == true }

  init(store: WorkoutSetupStore) {
    self.store = store
    if let data = UserDefaults.standard.data(forKey: Self.settingsKey) {
      settings = try? JSONDecoder().decode(Settings.self, from: data)
    }
  }

  func connect(address: String, token: String) throws {
    guard !isBusy else { return }
    let address = address.trimmingCharacters(in: .whitespacesAndNewlines)
    guard var url = URLComponents(string: address), url.scheme?.lowercased() == "https",
      let host = url.host, !host.isEmpty, url.user == nil, url.password == nil,
      url.query == nil, url.fragment == nil, url.path.isEmpty || url.path == "/"
    else { throw BackupError.invalidURL }
    url.scheme = "https"
    url.host = host.lowercased()
    url.path = ""
    if url.port == 443 { url.port = nil }
    guard let origin = url.url?.absoluteString else { throw BackupError.invalidURL }

    let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !token.isEmpty, token.utf8.allSatisfy({ (33...126).contains($0) && $0 != 44 })
    else { throw BackupError.missingToken }
    let next =
      if let settings, settings.origin == origin { settings } else {
        try Settings(origin: origin, awaitingRestoreChoice: !store.hasLoggedWorkouts())
      }
    try BackupKeychain.save(token)
    try save(next)
    message = nil
    issue = nil
    requestUpload()
  }

  func disconnect() throws {
    guard !isBusy else { return }
    try BackupKeychain.remove()
    UserDefaults.standard.removeObject(forKey: Self.settingsKey)
    settings = nil
    message = nil
    issue = nil
  }

  func status(for record: WorkoutLogRecord) -> String {
    guard let origin else { return "On this iPhone" }
    return record.isBackedUp(to: origin) ? "Backed up" : "Waiting to upload"
  }

  func exportWorkout(id: UUID, revision: Int) async throws -> Data {
    try await client().exportWorkout(id: id, revision: revision)
  }

  func syncNow() {
    guard !isBusy, var next = settings else { return }
    do {
      next.awaitingRestoreChoice = false
      try save(next)
      requestUpload()
    } catch {
      issue = error.localizedDescription
    }
  }

  func requestUpload() {
    guard settings != nil, !awaitingRestoreChoice else { return }
    if isBusy {
      needsAnotherUpload = true
      return
    }
    operation = .upload
    Task {
      repeat {
        needsAnotherUpload = false
        await uploadPending()
      } while needsAnotherUpload
      operation = nil
    }
  }

  func restore(includeEquipment: Bool) {
    guard !isBusy, settings != nil else { return }
    operation = .restore
    issue = nil
    message = nil
    Task {
      defer {
        operation = nil
        if needsAnotherUpload && issue == nil { requestUpload() }
      }
      do {
        let client = try client()
        guard var next = settings else { return }
        let initialProfile = includeEquipment ? try store.backupProfile() : nil
        let profile = try await client.profile()
        var cursor: String?
        var restored = 0
        var keptLocal = 0
        var visited = Set<String>()
        repeat {
          let page = try await client.workoutPage(cursor: cursor)
          for item in page.items {
            if try store.needsRestore(id: item.id, revision: item.revision, origin: next.origin) {
              let workout = try await client.workout(id: item.id)
              guard workout.revision >= item.revision else { throw BackupError.invalidResponse }
              switch try store.restoreWorkout(workout, origin: next.origin) {
              case .saved: restored += 1
              case .keptLocal: keptLocal += 1
              case .current: break
              }
            }
          }
          cursor = page.nextCursor
          if let cursor, !visited.insert(cursor).inserted { throw BackupError.invalidResponse }
        } while cursor != nil

        if let initialProfile, let profile {
          guard try store.backupProfile() == initialProfile else {
            throw BackupError.profileChangedDuringRestore
          }
          try store.restoreProfile(profile.document)
        }
        next.awaitingRestoreChoice = false
        next.profileRevision = profile?.revision ?? 0
        next.profileBaseline = try store.backupProfile()
        next.pendingProfile = nil
        try save(next)
        message = "Restored \(restored) \(restored == 1 ? "workout" : "workouts")."
        if keptLocal > 0 {
          issue =
            "Kept \(keptLocal) local \(keptLocal == 1 ? "workout" : "workouts") with unacknowledged revisions."
        }
      } catch {
        issue = error.localizedDescription
      }
    }
  }

  private func uploadPending() async {
    message = nil
    issue = nil
    do {
      let client = try client()
      guard let settings else { return }
      var hasWorkoutConflict = false
      for workout in try store.awaitingUpload(to: settings.origin) {
        do {
          let revision = try await client.upload(workout)
          try store.acknowledgeUpload(id: workout.id, revision: revision, origin: settings.origin)
        } catch BackupError.conflict {
          hasWorkoutConflict = true
        }
      }
      try await uploadProfile(using: client)
      if hasWorkoutConflict { throw BackupError.conflict }
      message = "Backup is up to date."
    } catch {
      issue = error.localizedDescription
    }
  }

  private func uploadProfile(using client: BackupClient) async throws {
    while var next = settings {
      let local = try store.backupProfile()
      if next.pendingProfile == nil && next.profileBaseline == local { return }
      if next.profileBaseline == nil && next.pendingProfile == nil,
        let remote = try await client.profile()
      {
        guard remote.document == local else { throw BackupError.conflict }
        next.profileRevision = remote.revision
        next.profileBaseline = local
        try save(next)
        continue
      }

      let pending = next.pendingProfile ?? local
      next.pendingProfile = pending
      try save(next)
      let revision = try await client.uploadProfile(pending, baseRevision: next.profileRevision)
      next.profileRevision = revision
      next.profileBaseline = pending
      next.pendingProfile = nil
      try save(next)
    }
  }

  private func client() throws -> BackupClient {
    guard let settings, let url = URL(string: settings.origin) else { throw BackupError.invalidURL }
    guard let token = try BackupKeychain.token() else { throw BackupError.missingToken }
    return BackupClient(baseURL: url, token: token)
  }

  private func save(_ next: Settings) throws {
    let data = try JSONEncoder().encode(next)
    UserDefaults.standard.set(data, forKey: Self.settingsKey)
    settings = next
  }
}
