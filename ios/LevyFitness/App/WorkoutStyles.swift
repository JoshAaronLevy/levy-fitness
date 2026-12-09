import SwiftUI
import UIKit

enum WorkoutStyle {
  static let background = Color(uiColor: .systemGroupedBackground)
  static let surface = Color(uiColor: .secondarySystemGroupedBackground)
  static let mint = Color(red: 0.50, green: 0.94, blue: 0.76)
  static let ink = Color(red: 0.08, green: 0.15, blue: 0.13)

  static var headingFont: Font {
    let name = "BarlowSemiCondensed-SemiBold"
    if UIFont(name: name, size: 36) != nil {
      return .custom(name, size: 36, relativeTo: .largeTitle)
    }
    return .system(.largeTitle, design: .rounded).weight(.semibold)
  }

  static let numberFont = Font.system(.title3, design: .monospaced).weight(.semibold)
}

struct WorkoutRow<Content: View>: View {
  @Environment(\.dynamicTypeSize) private var textSize

  let title: LocalizedStringKey
  @ViewBuilder let content: () -> Content

  var body: some View {
    let layout =
      textSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
      : AnyLayout(HStackLayout(spacing: 12))

    layout {
      Text(title)
        .font(.headline)
        .frame(maxWidth: .infinity, alignment: .leading)

      content()
    }
    .padding(16)
    .frame(minHeight: 56)
    .background(WorkoutStyle.surface, in: RoundedRectangle(cornerRadius: 18))
  }
}

struct WorkoutActionStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.headline)
      .multilineTextAlignment(.center)
      .foregroundStyle(isEnabled ? WorkoutStyle.ink : .secondary)
      .frame(maxWidth: .infinity, minHeight: 48)
      .padding(.horizontal, 16)
      .padding(.vertical, 4)
      .background(
        isEnabled
          ? WorkoutStyle.mint.opacity(configuration.isPressed ? 0.85 : 1) : WorkoutStyle.surface,
        in: RoundedRectangle(cornerRadius: 16)
      )
  }
}
