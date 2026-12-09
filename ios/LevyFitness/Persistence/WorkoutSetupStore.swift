import Foundation
import Observation
import SwiftData

@Model
final class WorkoutSetupRecord {
  @Attribute(.unique) private(set) var id = "workout-setup"
  var data: Data

  init(data: Data) {
    self.data = data
  }
}

@Observable
@MainActor
final class WorkoutSetupStore {
  let container: ModelContainer
  let catalog: ExerciseCatalog
  private(set) var setup: WorkoutSetup
  var showsSaveError = false

  init(container: ModelContainer, catalog: ExerciseCatalog) throws {
    self.container = container
    self.catalog = catalog
    if let record = try Self.fetchRecord(in: container.mainContext) {
      setup = try JSONDecoder().decode(WorkoutSetup.self, from: record.data)
    } else {
      setup = WorkoutSetup()
    }
  }

  func update(_ change: (inout WorkoutSetup) -> Void) {
    change(&setup)
    save()
  }

  func save() {
    let context = container.mainContext
    do {
      let data = try JSONEncoder().encode(setup)
      if let record = try Self.fetchRecord(in: context) {
        record.data = data
      } else {
        context.insert(WorkoutSetupRecord(data: data))
      }
      try context.save()
      showsSaveError = false
    } catch {
      context.rollback()
      showsSaveError = true
    }
  }

  private static func fetchRecord(in context: ModelContext) throws -> WorkoutSetupRecord? {
    var request = FetchDescriptor<WorkoutSetupRecord>()
    request.fetchLimit = 1
    return try context.fetch(request).first
  }
}
