import Foundation

struct DumbbellRange {
  static let stepHundredths = 500

  let lightest: Int
  let heaviest: Int

  init(lightest: String, heaviest: String, locale: Locale) throws {
    guard let low = Self.hundredths(from: lightest, locale: locale),
      let high = Self.hundredths(from: heaviest, locale: locale)
    else {
      throw InputError.invalidWeight
    }
    guard high > low else {
      throw InputError.reversedRange
    }
    guard (high - low).isMultiple(of: Self.stepHundredths) else {
      throw InputError.invalidStep
    }
    self.lightest = low
    self.heaviest = high
  }

  init?(lightestHundredths: Int, heaviestHundredths: Int) {
    guard lightestHundredths > 0, heaviestHundredths > lightestHundredths,
      (heaviestHundredths - lightestHundredths).isMultiple(of: Self.stepHundredths)
    else { return nil }
    lightest = lightestHundredths
    heaviest = heaviestHundredths
  }

  func contains(_ weight: Int) -> Bool {
    (lightest...heaviest).contains(weight)
      && (weight - lightest).isMultiple(of: Self.stepHundredths)
  }

  static func display(_ hundredths: Int?, locale: Locale) -> String {
    guard let hundredths else { return "" }
    let pounds = Decimal(hundredths) / 100
    return pounds.formatted(
      .number.locale(locale).grouping(.never).precision(.fractionLength(0...2)))
  }

  static func hundredths(from input: String, locale: Locale) -> Int? {
    let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
    let parts = text.components(separatedBy: locale.decimalSeparator ?? ".")
    let whole = parts[0]
    let fraction = parts.count == 2 ? parts[1] : ""

    guard parts.count <= 2, fraction.count <= 2,
      (whole + fraction).utf8.allSatisfy({ (48...57).contains($0) })
    else { return nil }

    let digits = whole + fraction.padding(toLength: 2, withPad: "0", startingAt: 0)
    guard let value = Int(digits), value > 0 else { return nil }
    return value
  }

  enum InputError: LocalizedError {
    case invalidWeight
    case reversedRange
    case invalidStep

    var errorDescription: String? {
      switch self {
      case .invalidWeight:
        "Enter both weights in pounds, using up to two decimal places."
      case .reversedRange:
        "The heaviest weight must be greater than the lightest."
      case .invalidStep:
        "The weight range must span a whole number of 5 lb steps."
      }
    }
  }
}
