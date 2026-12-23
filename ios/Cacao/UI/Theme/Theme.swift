import SwiftUI

struct ThemeColors: Equatable, Sendable {
  let background: Color
  let surface: Color
  let onSurface: Color
  let muted: Color
  let outline: Color
  let primary: Color
  let onPrimary: Color
  let secondary: Color
  let onSecondary: Color
  let locked: Color
  let onLocked: Color
  let danger: Color
}

struct ThemeShape: Equatable, Sendable {
  let radius: CGFloat
  let border: CGFloat
  let hardShadow: CGFloat
}

struct Theme: Equatable, Sendable, Identifiable {
  let id: String
  let nameZh: String
  let nameEn: String
  let dark: Bool
  let colors: ThemeColors
  let numberFont: String
  let titleSerif: Bool
  let shape: ThemeShape

  func name(_ strings: Strings) -> String { strings.code == "en" ? nameEn : nameZh }

  /// The bundled face has digits and Latin only; Chinese falls back to the system font.
  func display(
    _ size: CGFloat, _ weight: Font.Weight = .bold, relativeTo style: Font.TextStyle = .title2
  ) -> Font {
    .custom(numberFont, size: size, relativeTo: style).weight(weight).monospacedDigit()
  }
}

extension EnvironmentValues {
  @Entry var theme = Theme.cocoaMilk
}

extension Color {
  init(hex: UInt32) {
    self.init(
      red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255)
  }
}
