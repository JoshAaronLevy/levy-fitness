import Foundation

struct WarmUpMove: Codable, Identifiable {
  enum Focus: String, Codable, CaseIterable {
    case upperBody, lowerBody, wholeBody
  }

  let id: String
  let focus: Focus
  let name: String
  let cue: String
}

struct WarmUpCatalog: Decodable {
  static let segmentCount = 8
  private let schemaVersion: Int
  private let movements: [WarmUpMove]

  static func bundled() throws -> Self {
    guard let file = Bundle.main.url(forResource: "warmups.v1", withExtension: "json") else {
      throw CatalogError.missingResource
    }
    let catalog = try JSONDecoder().decode(Self.self, from: Data(contentsOf: file))
    guard catalog.schemaVersion == 1, catalog.movements.count >= segmentCount,
      Set(catalog.movements.map(\.id)).count == catalog.movements.count,
      WarmUpMove.Focus.allCases.allSatisfy({ focus in
        catalog.movements.filter { $0.focus == focus }.count >= 2
      })
    else { throw CatalogError.invalidCatalog }
    return catalog
  }

  func draw() -> [WarmUpMove] {
    let balanced = WarmUpMove.Focus.allCases.flatMap { focus in
      movements.filter { $0.focus == focus }.shuffled().prefix(2)
    }
    let chosenIDs = Set(balanced.map(\.id))
    let extras = movements.filter { !chosenIDs.contains($0.id) }.shuffled()
      .prefix(Self.segmentCount - balanced.count)
    return (balanced + extras).shuffled()
  }

  private enum CatalogError: Error {
    case missingResource, invalidCatalog
  }
}
