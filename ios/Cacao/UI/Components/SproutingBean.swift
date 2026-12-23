import SwiftUI

/// The app's logo; the sprout grows once when it appears.
struct SproutingBean: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var grown = false
  var size: CGFloat = 168

  var body: some View {
    let unit = size / 120
    ZStack {
      Circle().fill(Color(hex: 0xBDEFD8))
      ZStack {
        Stem()
          .trim(from: 0, to: grown ? 1 : 0)
          .stroke(Color(hex: 0x2E9C70), style: StrokeStyle(lineWidth: 5 * unit, lineCap: .round))
          .animation(animation(delay: 0.25), value: grown)
        Leaf(
          tip: CGPoint(x: 36, y: 42), base: CGPoint(x: 60, y: 46), over: CGPoint(x: 42, y: 32),
          under: CGPoint(x: 46, y: 54)
        )
        .fill(Color(hex: 0x2E9C70))
        .scaleEffect(grown ? 1 : 0, anchor: UnitPoint(x: 0.5, y: 46 / 120))
        .animation(animation(delay: 0.55), value: grown)
        Leaf(
          tip: CGPoint(x: 86, y: 34), base: CGPoint(x: 60, y: 40), over: CGPoint(x: 78, y: 24),
          under: CGPoint(x: 76, y: 48)
        )
        .fill(Color(hex: 0x3DBB85))
        .scaleEffect(grown ? 1 : 0, anchor: UnitPoint(x: 0.5, y: 40 / 120))
        .animation(animation(delay: 0.7), value: grown)
        Ellipse()
          .fill(Color(hex: 0x6B3B22))
          .frame(width: 64 * unit, height: 44 * unit)
          .position(x: 60 * unit, y: 82 * unit)
        Crease()
          .stroke(Color(hex: 0xC9A386), style: StrokeStyle(lineWidth: 3 * unit, lineCap: .round))
      }
      .offset(y: -4 * unit)
      .scaleEffect(0.8)
    }
    .frame(width: size, height: size)
    .onAppear { grown = true }
    .accessibilityHidden(true)
  }

  private func animation(delay: Double) -> Animation? {
    reduceMotion ? nil : .spring(duration: 0.6, bounce: 0.25).delay(delay)
  }

  private struct Stem: Shape {
    func path(in rect: CGRect) -> Path {
      Path { path in
        path.move(to: CGPoint(x: 60, y: 62).scaled(to: rect))
        path.addLine(to: CGPoint(x: 60, y: 36).scaled(to: rect))
      }
    }
  }

  private struct Leaf: Shape {
    let tip, base, over, under: CGPoint

    func path(in rect: CGRect) -> Path {
      Path { path in
        path.move(to: base.scaled(to: rect))
        path.addQuadCurve(to: tip.scaled(to: rect), control: over.scaled(to: rect))
        path.addQuadCurve(to: base.scaled(to: rect), control: under.scaled(to: rect))
      }
    }
  }

  private struct Crease: Shape {
    func path(in rect: CGRect) -> Path {
      Path { path in
        path.move(to: CGPoint(x: 36, y: 82).scaled(to: rect))
        path.addQuadCurve(
          to: CGPoint(x: 84, y: 82).scaled(to: rect),
          control: CGPoint(x: 60, y: 72).scaled(to: rect))
      }
    }
  }
}

extension CGPoint {
  fileprivate func scaled(to rect: CGRect) -> CGPoint {
    CGPoint(x: x * rect.width / 120, y: y * rect.height / 120)
  }
}
