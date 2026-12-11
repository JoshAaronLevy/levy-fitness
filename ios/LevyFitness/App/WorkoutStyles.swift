import SwiftUI
import UIKit

enum WorkoutStyle {
  static let background = adaptive(light: 0xF8F2E9, dark: 0x211922)
  static let surface = adaptive(light: 0xFFFCF7, dark: 0x302632)
  static let outline = adaptive(light: 0xDED1C6, dark: 0x564756)
  static let link = adaptive(light: 0x63309F, dark: 0xD9BBFF)
  static let mint = Color(red: 0.50, green: 0.94, blue: 0.76)
  static let ink = Color(red: 0.08, green: 0.15, blue: 0.13)
  static let plum = Color(uiColor: rgb(0x291C36))
  static let lilac = Color(uiColor: rgb(0xDCC5FF))
  static let peach = Color(uiColor: rgb(0xFFB7A0))
  static let gold = Color(uiColor: rgb(0xF9DD82))
  static let paper = Color(uiColor: rgb(0xFFF8EA))

  private static func adaptive(light: UInt32, dark: UInt32) -> Color {
    Color(
      uiColor: UIColor { traits in
        rgb(traits.userInterfaceStyle == .dark ? dark : light)
      })
  }

  private static func rgb(_ value: UInt32) -> UIColor {
    UIColor(
      red: Double((value >> 16) & 255) / 255,
      green: Double((value >> 8) & 255) / 255,
      blue: Double(value & 255) / 255,
      alpha: 1)
  }

  static var headingFont: Font { displayFont(size: 36) }

  static func displayFont(size: CGFloat) -> Font {
    let name = "BarlowSemiCondensed-SemiBold"
    if UIFont(name: name, size: size) != nil {
      return .custom(name, size: size, relativeTo: .largeTitle)
    }
    return .system(.largeTitle, design: .rounded).weight(.semibold)
  }

  static let numberFont = Font.system(.title3, design: .monospaced).weight(.semibold)
}

extension MuscleGroup {
  var workoutColor: Color {
    switch self {
    case .biceps: WorkoutStyle.lilac
    case .shoulders: WorkoutStyle.gold
    case .triceps: WorkoutStyle.peach
    case .legs: WorkoutStyle.mint
    }
  }

  var workoutSymbol: String {
    switch self {
    case .biceps: "bolt.fill"
    case .shoulders: "arrow.up.right"
    case .triceps: "arrow.down.right"
    case .legs: "shoe.fill"
    }
  }
}

struct WorkoutHero: View {
  @Environment(\.dynamicTypeSize) private var textSize

  let title: LocalizedStringKey
  var subtitle: LocalizedStringKey?
  let symbol: String
  let color: Color

  var body: some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 6) {
        Text(title)
          .font(WorkoutStyle.headingFont)
          .accessibilityAddTraits(.isHeader)
        if let subtitle {
          Text(subtitle)
            .font(.subheadline.weight(.medium))
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)

      if textSize <= .xxLarge {
        WorkoutSticker(symbol: symbol)
      }
    }
    .foregroundStyle(WorkoutStyle.plum)
    .padding(20)
    .frame(minHeight: 132)
    .workoutHeroCard(color: color)
  }
}

struct WorkoutSticker: View {
  let symbol: String

  var body: some View {
    ZStack {
      Circle()
        .strokeBorder(
          WorkoutStyle.plum.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [2, 4])
        )
        .frame(width: 72, height: 72)
      Image(systemName: symbol)
        .font(.system(size: 28, weight: .heavy, design: .rounded))
        .frame(width: 58, height: 58)
        .background {
          RoundedRectangle(cornerRadius: 18)
            .fill(WorkoutStyle.paper)
            .shadow(color: WorkoutStyle.plum, radius: 0, x: 2, y: 3)
        }
        .overlay {
          RoundedRectangle(cornerRadius: 18)
            .strokeBorder(WorkoutStyle.plum, lineWidth: 1.5)
        }
        .rotationEffect(.degrees(-11))
      Image(systemName: "sparkle")
        .font(.system(size: 17, weight: .semibold))
        .offset(x: 30, y: -29)
      Circle()
        .fill(WorkoutStyle.plum)
        .frame(width: 5, height: 5)
        .offset(x: -30, y: 25)
    }
    .frame(width: 78, height: 80)
    .accessibilityHidden(true)
  }
}

struct WorkoutSymbol: View {
  let name: String
  let color: Color

  var body: some View {
    Image(systemName: name)
      .font(.body.weight(.bold))
      .foregroundStyle(WorkoutStyle.plum)
      .frame(width: 37, height: 37)
      .background(color, in: RoundedRectangle(cornerRadius: 12))
      .accessibilityHidden(true)
  }
}

struct WorkoutMetric: View {
  let value: String
  let title: LocalizedStringKey
  let symbol: String
  let color: Color

  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      Image(systemName: symbol)
        .font(.subheadline.weight(.bold))
        .accessibilityHidden(true)
      Text(value)
        .font(.title2.weight(.bold).monospacedDigit())
      Text(title)
        .font(.subheadline)
    }
    .foregroundStyle(WorkoutStyle.plum)
    .padding(14)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(color, in: RoundedRectangle(cornerRadius: 17))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(title))
    .accessibilityValue(Text(value))
  }
}

struct WorkoutMetrics<Content: View>: View {
  @Environment(\.dynamicTypeSize) private var textSize
  @ViewBuilder let content: () -> Content

  var body: some View {
    let layout =
      textSize >= .xxxLarge
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
      : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
    layout(content)
  }
}

struct WorkoutPanel<Content: View>: View {
  let title: LocalizedStringKey
  let symbol: String
  let color: Color
  @ViewBuilder let content: () -> Content

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 10) {
        WorkoutSymbol(name: symbol, color: color)
        Text(title)
          .font(.title3.weight(.bold))
          .accessibilityAddTraits(.isHeader)
      }
      content()
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .workoutCard()
  }
}

struct WorkoutLinkCard<Content: View>: View {
  let symbol: String
  let color: Color
  @ViewBuilder let content: () -> Content

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      WorkoutSymbol(name: symbol, color: color)
      VStack(alignment: .leading, spacing: 4, content: content)
        .frame(maxWidth: .infinity, alignment: .leading)
      Image(systemName: "chevron.right")
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.secondary)
        .frame(height: 37)
        .accessibilityHidden(true)
    }
    .padding(14)
    .contentShape(Rectangle())
    .workoutCard()
  }
}

extension View {
  func workoutHeroCard(color: Color) -> some View {
    background {
      RoundedRectangle(cornerRadius: 25)
        .fill(color)
        .shadow(color: WorkoutStyle.plum.opacity(0.82), radius: 0, x: 2, y: 4)
    }
    .overlay {
      RoundedRectangle(cornerRadius: 25)
        .strokeBorder(WorkoutStyle.plum, lineWidth: 1.5)
        .allowsHitTesting(false)
    }
  }

  func workoutCard() -> some View {
    background(WorkoutStyle.surface, in: RoundedRectangle(cornerRadius: 20))
      .overlay {
        RoundedRectangle(cornerRadius: 20)
          .strokeBorder(WorkoutStyle.outline, lineWidth: 1)
          .allowsHitTesting(false)
      }
  }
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
    .workoutCard()
  }
}

struct WorkoutActionStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled
  var accent: Color?
  var symbol: String?

  func makeBody(configuration: Configuration) -> some View {
    HStack(spacing: 10) {
      configuration.label
      if let symbol {
        Image(systemName: symbol).accessibilityHidden(true)
      }
    }
    .font(.headline)
    .multilineTextAlignment(.center)
    .foregroundStyle(
      isEnabled ? (accent == nil ? WorkoutStyle.ink : WorkoutStyle.plum) : .secondary
    )
    .frame(maxWidth: .infinity, minHeight: 48)
    .padding(.horizontal, 16)
    .padding(.vertical, 4)
    .background {
      RoundedRectangle(cornerRadius: 16)
        .fill(
          isEnabled
            ? (accent ?? WorkoutStyle.mint).opacity(configuration.isPressed ? 0.85 : 1)
            : WorkoutStyle.surface
        )
        .shadow(
          color: accent != nil && isEnabled ? WorkoutStyle.plum.opacity(0.22) : .clear,
          radius: 2, y: configuration.isPressed ? 0 : 2)
    }
  }
}
