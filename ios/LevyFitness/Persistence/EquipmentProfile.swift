import SwiftData

@Model
final class EquipmentProfile {
  @Attribute(.unique) private(set) var id = "equipment"
  private(set) var lightestDumbbellHundredths: Int
  private(set) var heaviestDumbbellHundredths: Int

  init(range: DumbbellRange) {
    lightestDumbbellHundredths = range.lightest
    heaviestDumbbellHundredths = range.heaviest
  }

  func setDumbbellRange(_ range: DumbbellRange) {
    lightestDumbbellHundredths = range.lightest
    heaviestDumbbellHundredths = range.heaviest
  }
}
