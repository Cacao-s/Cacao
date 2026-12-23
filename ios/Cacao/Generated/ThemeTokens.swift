// 自動產生，請勿手改。來源：shared/tokens/themes.json；產生：python tools/codegen/tokens.py
import SwiftUI

extension Theme {
  static let cocoaMilk = Theme(
    id: "cocoa_milk",
    nameZh: "可可牛奶",
    nameEn: "Cocoa Milk",
    dark: false,
    colors: ThemeColors(
      background: Color(hex: 0xFBF6EF),
      surface: Color(hex: 0xFFFFFF),
      onSurface: Color(hex: 0x2A1A12),
      muted: Color(hex: 0x6E5A4C),
      outline: Color(hex: 0xD9C8B6),
      primary: Color(hex: 0x6B3B22),
      onPrimary: Color(hex: 0xFFFFFF),
      secondary: Color(hex: 0x2F7D6D),
      onSecondary: Color(hex: 0xFFFFFF),
      locked: Color(hex: 0xE9B44C),
      onLocked: Color(hex: 0x2A1A12),
      danger: Color(hex: 0xB3261E)
    ),
    numberFont: "Fraunces",
    titleSerif: true,
    shape: ThemeShape(radius: 22, border: 0, hardShadow: 0)
  )

  static let colorBlocks = Theme(
    id: "color_blocks",
    nameZh: "彩色積木",
    nameEn: "Color Blocks",
    dark: false,
    colors: ThemeColors(
      background: Color(hex: 0xFFFBF0),
      surface: Color(hex: 0xFFFFFF),
      onSurface: Color(hex: 0x161616),
      muted: Color(hex: 0x4A4A4A),
      outline: Color(hex: 0x161616),
      primary: Color(hex: 0x2D5BFF),
      onPrimary: Color(hex: 0xFFFFFF),
      secondary: Color(hex: 0x3DDC97),
      onSecondary: Color(hex: 0x161616),
      locked: Color(hex: 0xFFD23F),
      onLocked: Color(hex: 0x161616),
      danger: Color(hex: 0xD7263D)
    ),
    numberFont: "Rubik",
    titleSerif: false,
    shape: ThemeShape(radius: 16, border: 2.5, hardShadow: 4)
  )

  static let marshmallow = Theme(
    id: "marshmallow",
    nameZh: "棉花糖",
    nameEn: "Marshmallow",
    dark: false,
    colors: ThemeColors(
      background: Color(hex: 0xF6F1FF),
      surface: Color(hex: 0xFFFFFF),
      onSurface: Color(hex: 0x2B2350),
      muted: Color(hex: 0x6C6590),
      outline: Color(hex: 0xDCD2FF),
      primary: Color(hex: 0x6A51F0),
      onPrimary: Color(hex: 0xFFFFFF),
      secondary: Color(hex: 0xBDEFD8),
      onSecondary: Color(hex: 0x134A35),
      locked: Color(hex: 0xFFE59A),
      onLocked: Color(hex: 0x5E4700),
      danger: Color(hex: 0xC2410C)
    ),
    numberFont: "Nunito",
    titleSerif: false,
    shape: ThemeShape(radius: 28, border: 0, hardShadow: 0)
  )

  static let starryGold = Theme(
    id: "starry_gold",
    nameZh: "星夜金幣",
    nameEn: "Starry Gold",
    dark: true,
    colors: ThemeColors(
      background: Color(hex: 0x12142B),
      surface: Color(hex: 0x1D2042),
      onSurface: Color(hex: 0xF4F1E8),
      muted: Color(hex: 0xA9AACB),
      outline: Color(hex: 0x34386A),
      primary: Color(hex: 0xF5C451),
      onPrimary: Color(hex: 0x2A1E00),
      secondary: Color(hex: 0x5FE3B5),
      onSecondary: Color(hex: 0x0A2A20),
      locked: Color(hex: 0xF5C451),
      onLocked: Color(hex: 0x2A1E00),
      danger: Color(hex: 0xFF8A80)
    ),
    numberFont: "Sora",
    titleSerif: false,
    shape: ThemeShape(radius: 20, border: 0, hardShadow: 0)
  )

  static let all: [Theme] = [.cocoaMilk, .colorBlocks, .marshmallow, .starryGold]
}
