import SwiftUI

struct Avatar: View {
  @Environment(\.theme) private var theme
  let member: Member
  var size: CGFloat = 48

  private static let colors: [String: UInt32] = [
    "peach": 0xF2C6A0, "mint": 0xBFD8C2, "lilac": 0xD9CCF2,
    "sky": 0xBFDDF2, "butter": 0xF2E3A0, "rose": 0xF2BFC8,
  ]

  var body: some View {
    Text(member.name.prefix(1))
      .font(.system(size: size / 2.3, weight: .bold, design: .rounded))
      .foregroundStyle(Color(hex: 0x2A1A12))
      .frame(width: size, height: size)
      .background(Color(hex: Self.colors[member.avatarColor] ?? 0xD9C8B6), in: .circle)
      .overlay { Circle().strokeBorder(theme.colors.outline, lineWidth: theme.shape.border) }
      .accessibilityHidden(true)
  }
}

struct CuteLock: View {
  @Environment(\.theme) private var theme
  var size: CGFloat = 20

  var body: some View {
    Canvas { context, canvas in
      let w = canvas.width
      let h = canvas.height
      var shackle = Path()
      shackle.move(to: CGPoint(x: w * 0.24, y: h * 0.46))
      shackle.addLine(to: CGPoint(x: w * 0.24, y: h * 0.32))
      shackle.addArc(
        center: CGPoint(x: w * 0.5, y: h * 0.32), radius: w * 0.26, startAngle: .degrees(180),
        endAngle: .degrees(0), clockwise: false)
      shackle.addLine(to: CGPoint(x: w * 0.76, y: h * 0.46))
      context.stroke(
        shackle, with: .color(theme.colors.muted),
        style: StrokeStyle(lineWidth: w * 0.13, lineCap: .round))

      let body = CGRect(x: w * 0.08, y: h * 0.42, width: w * 0.84, height: h * 0.56)
      context.fill(
        Path(roundedRect: body, cornerRadius: w * 0.2), with: .color(theme.colors.locked))

      let c = CGPoint(x: w * 0.5, y: h * 0.69)
      let r = w * 0.17
      var heart = Path()
      heart.move(to: CGPoint(x: c.x, y: c.y + r * 0.95))
      heart.addCurve(
        to: CGPoint(x: c.x, y: c.y - r * 0.35),
        control1: CGPoint(x: c.x - r * 1.4, y: c.y + r * 0.1),
        control2: CGPoint(x: c.x - r * 0.9, y: c.y - r * 1.1))
      heart.addCurve(
        to: CGPoint(x: c.x, y: c.y + r * 0.95),
        control1: CGPoint(x: c.x + r * 0.9, y: c.y - r * 1.1),
        control2: CGPoint(x: c.x + r * 1.4, y: c.y + r * 0.1))
      context.fill(heart, with: .color(theme.colors.onLocked))
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }
}
