import SwiftUI

private struct CardSurface: ViewModifier {
  @Environment(\.theme) private var theme
  var fill: Color?
  var highlight: Color?
  var radius: CGFloat?

  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius ?? theme.shape.radius, style: .continuous)
    let soft = theme.shape.hardShadow == 0 && !theme.dark
    content
      .background {
        if theme.shape.hardShadow > 0 {
          shape.fill(theme.colors.outline)
            .offset(x: theme.shape.hardShadow, y: theme.shape.hardShadow)
        }
        shape.fill(fill ?? theme.colors.surface)
          .shadow(color: theme.colors.onSurface.opacity(soft ? 0.05 : 0), radius: 1, y: 1)
          .shadow(color: theme.colors.onSurface.opacity(soft ? 0.07 : 0), radius: 10, y: 5)
      }
      .overlay {
        shape.strokeBorder(highlight ?? theme.colors.outline, lineWidth: lineWidth)
      }
      .contentShape(shape)
  }

  private var lineWidth: CGFloat {
    if highlight != nil { return max(theme.shape.border, 2) }
    return theme.dark ? max(theme.shape.border, 1) : theme.shape.border
  }
}

extension View {
  func card(fill: Color? = nil, highlight: Color? = nil, radius: CGFloat? = nil) -> some View {
    modifier(CardSurface(fill: fill, highlight: highlight, radius: radius))
  }
}

struct PressScale: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
      .opacity(configuration.isPressed && reduceMotion ? 0.7 : 1)
      .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
  }
}

struct WideButton: ButtonStyle {
  enum Kind { case filled, outlined }

  @Environment(\.theme) private var theme
  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  var kind = Kind.filled
  var compact = false

  func makeBody(configuration: Configuration) -> some View {
    let shape = RoundedRectangle(cornerRadius: compact ? 22 : 16, style: .continuous)
    configuration.label
      .font(.system(compact ? .subheadline : .headline).weight(.semibold))
      .multilineTextAlignment(.center)
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
      .frame(maxWidth: compact ? nil : .infinity, minHeight: compact ? 44 : 54)
      .foregroundStyle(kind == .filled ? theme.colors.onPrimary : theme.colors.primary)
      .background(kind == .filled ? theme.colors.primary : theme.colors.surface, in: shape)
      .overlay {
        shape.strokeBorder(
          kind == .filled ? theme.colors.outline : theme.colors.primary,
          lineWidth: kind == .filled ? theme.shape.border : max(theme.shape.border, 1.5))
      }
      .contentShape(shape)
      .opacity(isEnabled ? 1 : 0.45)
      .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
      .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
  }
}

struct QuietButton: ButtonStyle {
  @Environment(\.theme) private var theme
  var destructive = false

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.body.weight(.medium))
      .foregroundStyle(destructive ? theme.colors.danger : theme.colors.primary)
      .frame(minWidth: 44, minHeight: 44)
      .contentShape(.rect)
      .opacity(configuration.isPressed ? 0.5 : 1)
  }
}

extension ButtonStyle where Self == WideButton {
  static var filled: WideButton { WideButton() }
  static var outlined: WideButton { WideButton(kind: .outlined) }
  static var pill: WideButton { WideButton(compact: true) }
}

extension ButtonStyle where Self == QuietButton {
  static var quiet: QuietButton { QuietButton() }
  static var quietDestructive: QuietButton { QuietButton(destructive: true) }
}

extension ButtonStyle where Self == PressScale {
  static var pressScale: PressScale { PressScale() }
}
