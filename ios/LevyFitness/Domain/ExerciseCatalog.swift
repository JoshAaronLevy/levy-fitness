import Foundation

enum MuscleGroup: String, Codable, CaseIterable, Identifiable {
  case biceps, shoulders, triceps, legs

  var id: Self { self }
  var name: String { rawValue.capitalized }
}

enum Equipment: String, Codable, CaseIterable, Identifiable {
  case dumbbells, pushUpBars, abRoller, chinUpBar, dipBars, adjustableBench

  var id: Self { self }

  var name: String {
    switch self {
    case .dumbbells: "Two adjustable dumbbells"
    case .pushUpBars: "Push-up bars"
    case .abRoller: "Ab roller wheel"
    case .chinUpBar: "Chin-up bar"
    case .dipBars: "Dip bars"
    case .adjustableBench: "Adjustable bench"
    }
  }
}

enum LoadBasis: String, Codable, Identifiable {
  case perDumbbell, sharedDumbbell, bodyweight

  var id: Self { self }

  var name: String {
    switch self {
    case .perDumbbell: "Two dumbbells · lb each"
    case .sharedDumbbell: "One shared dumbbell · lb"
    case .bodyweight: "Bodyweight"
    }
  }
}

struct Exercise: Decodable, Identifiable {
  enum Counting: String, Codable {
    case synchronized, bilateral, perArm, perLeg

    var label: String {
      switch self {
      case .synchronized: "Both arms together"
      case .bilateral: "Both legs together"
      case .perArm: "Reps per arm"
      case .perLeg: "Reps per leg"
      }
    }

    var cyclesPerRep: Int {
      switch self {
      case .synchronized, .bilateral: 1
      case .perArm, .perLeg: 2
      }
    }

    func repLabel(_ reps: Int) -> String {
      if cyclesPerRep == 2 { return "\(reps) per side" }
      return reps == 1 ? "1 rep" : "\(reps) reps"
    }
  }

  enum Phase: String, Codable {
    case lift, lower
  }

  struct LoadOption: Decodable {
    let basis: LoadBasis
    let requiredEquipment: Set<Equipment>
  }

  let id: String
  let name: String
  let group: MuscleGroup
  let structuredRank: Int
  let counting: Counting
  let startingPhase: Phase
  let setupCue: String
  let liftCue: String
  let lowerCue: String
  let loads: [LoadOption]

  func availableLoads(using equipment: Set<Equipment>) -> [LoadBasis] {
    loads.filter { $0.requiredEquipment.isSubset(of: equipment) }.map(\.basis)
  }
}

struct ExerciseCatalog: Decodable {
  let schemaVersion: Int
  let exercises: [Exercise]

  func exercises(for group: MuscleGroup) -> [Exercise] {
    exercises.filter { $0.group == group }.sorted { $0.structuredRank < $1.structuredRank }
  }

  static func bundled() throws -> Self {
    guard let file = Bundle.main.url(forResource: "exercises.v1", withExtension: "json") else {
      throw CatalogError.missingResource
    }
    let catalog = try JSONDecoder().decode(Self.self, from: Data(contentsOf: file))
    guard catalog.schemaVersion == 1,
      Set(catalog.exercises.map(\.id)).count == catalog.exercises.count,
      MuscleGroup.allCases.allSatisfy({ !catalog.exercises(for: $0).isEmpty }),
      catalog.exercises.allSatisfy({ !$0.loads.isEmpty })
    else {
      throw CatalogError.invalidCatalog
    }
    return catalog
  }

  private enum CatalogError: Error {
    case missingResource, invalidCatalog
  }
}
