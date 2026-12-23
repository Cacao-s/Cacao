import SwiftUI

struct PinPad: View {
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var entered = ""
  @State private var presses = 0
  @State private var misses = 0
  var enabled = true
  var onChange: () -> Void = {}
  let onComplete: (String) -> Bool

  private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)

  var body: some View {
    VStack(spacing: 28) {
      HStack(spacing: 18) {
        ForEach(0..<4, id: \.self) { index in
          Circle()
            .fill(index < entered.count ? theme.colors.primary : .clear)
            .strokeBorder(theme.colors.primary, lineWidth: 2)
            .frame(width: 18, height: 18)
            .scaleEffect(index < entered.count ? 1.1 : 1)
            .animation(.snappy(duration: 0.15), value: entered.count)
        }
      }
      .modifier(Shake(travel: reduceMotion ? 0 : 9, count: CGFloat(misses)))
      .animation(.linear(duration: 0.35), value: misses)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(strings(.pinProgress, entered.count))
      .accessibilityIdentifier("pin_dots")

      LazyVGrid(columns: columns, spacing: 12) {
        ForEach(1...9, id: \.self) { digit in key("\(digit)") }
        Color.clear.accessibilityHidden(true)
        key("0")
        deleteKey
      }
      .disabled(!enabled || entered.count == 4)
      .opacity(enabled ? 1 : 0.45)
    }
    .sensoryFeedback(.impact(weight: .light), trigger: presses)
    .sensoryFeedback(.error, trigger: misses)
  }

  private func key(_ digit: String) -> some View {
    Button {
      press(digit)
    } label: {
      Text(digit)
        .font(theme.display(28, .medium))
        .foregroundStyle(theme.colors.onSurface)
        .frame(maxWidth: .infinity, minHeight: 64)
        .card(radius: 20)
    }
    .buttonStyle(.pressScale)
    .accessibilityIdentifier("pin_key_\(digit)")
  }

  private var deleteKey: some View {
    Button {
      _ = entered.popLast()
      presses += 1
    } label: {
      Image(systemName: "delete.left")
        .font(.title2)
        .foregroundStyle(theme.colors.onSurface)
        .frame(maxWidth: .infinity, minHeight: 64)
        .contentShape(.rect)
    }
    .buttonStyle(.pressScale)
    .accessibilityLabel(strings(.taskDelete))
    .accessibilityIdentifier("pin_key_del")
  }

  private func press(_ digit: String) {
    guard entered.count < 4 else { return }
    entered += digit
    presses += 1
    onChange()
    guard entered.count == 4 else { return }
    Task {
      try? await Task.sleep(for: .milliseconds(120))
      if !onComplete(entered) { misses += 1 }
      entered = ""
    }
  }
}

private struct Shake: GeometryEffect {
  let travel: CGFloat
  var count: CGFloat

  var animatableData: CGFloat {
    get { count }
    set { count = newValue }
  }

  func effectValue(size: CGSize) -> ProjectionTransform {
    ProjectionTransform(CGAffineTransform(translationX: travel * sin(count * .pi * 6), y: 0))
  }
}
