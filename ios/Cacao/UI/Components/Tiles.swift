import SwiftUI

struct TileItem: Identifiable {
  let title: String
  var detail = ""
  let icon: String
  let tint: KeyPath<ThemeColors, Color> & Sendable
  let id: String
  let screen: Screen
}

struct TileGrid: View {
  @Environment(\.dynamicTypeSize) private var typeSize
  let items: [TileItem]

  var body: some View {
    let columns = typeSize.isAccessibilitySize ? 1 : 3
    LazyVGrid(
      columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 10
    ) {
      ForEach(items) { Tile(item: $0) }
    }
  }
}

private struct Tile: View {
  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  let item: TileItem

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: theme.shape.radius * 0.8, style: .continuous)
    Button {
      model.open(item.screen)
    } label: {
      VStack(alignment: .leading, spacing: 2) {
        Image(systemName: item.icon)
          .font(.title2.weight(.semibold))
          .accessibilityHidden(true)
        Spacer(minLength: 10)
        Text(item.title)
          .font(.callout.weight(.bold))
          .lineLimit(2)
          .minimumScaleFactor(0.8)
        if !item.detail.isEmpty {
          Text(item.detail).font(.caption).lineLimit(2, reservesSpace: true).opacity(0.8)
        }
      }
      .foregroundStyle(theme.colors.onSurface)
      .multilineTextAlignment(.leading)
      .padding(12)
      .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
      .background(theme.colors[keyPath: item.tint].opacity(0.3), in: shape)
      .overlay { shape.strokeBorder(theme.colors.outline, lineWidth: theme.shape.border) }
      .contentShape(shape)
    }
    .buttonStyle(.pressScale)
    .accessibilityIdentifier(item.id)
  }
}

struct NavRow: View {
  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  let title: String
  let icon: String
  var badge = 0
  let id: String
  let screen: Screen

  var body: some View {
    Button {
      model.open(screen)
    } label: {
      HStack(spacing: 14) {
        Image(systemName: icon)
          .font(.body.weight(.semibold))
          .foregroundStyle(theme.colors.primary)
          .frame(width: 28)
          .accessibilityHidden(true)
        Text(title).font(.body.weight(.medium)).foregroundStyle(theme.colors.onSurface)
        Spacer(minLength: 8)
        if badge > 0 {
          Text("\(badge)")
            .font(theme.display(14, relativeTo: .footnote))
            .foregroundStyle(theme.colors.onLocked)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(theme.colors.locked, in: .capsule)
        }
        Chevron()
      }
      .padding(.horizontal, 16)
      .frame(minHeight: 56)
      .contentShape(.rect)
    }
    .buttonStyle(.pressScale)
    .accessibilityIdentifier(id)
  }
}

struct Chevron: View {
  @Environment(\.theme) private var theme

  var body: some View {
    Image(systemName: "chevron.right")
      .font(.footnote.weight(.semibold))
      .foregroundStyle(theme.colors.muted)
      .accessibilityHidden(true)
  }
}

struct Pill: View {
  @Environment(\.theme) private var theme
  let text: String
  var highlighted = false

  var body: some View {
    Text(text)
      .font(.caption.weight(.bold))
      .foregroundStyle(highlighted ? theme.colors.onLocked : theme.colors.muted)
      .padding(.horizontal, 10)
      .padding(.vertical, 4)
      .background(highlighted ? theme.colors.locked : theme.colors.background, in: .capsule)
      .fixedSize()
  }
}

struct ProgressTrack: View {
  @Environment(\.theme) private var theme
  let fraction: Double

  var body: some View {
    GeometryReader { proxy in
      Capsule().fill(theme.colors.outline.opacity(theme.shape.border > 0 ? 0.15 : 0.45))
      Capsule()
        .fill(theme.colors.locked)
        .frame(width: max(proxy.size.width * min(max(fraction, 0), 1), fraction > 0 ? 12 : 0))
        .animation(.snappy(duration: 0.4), value: fraction)
    }
    .frame(height: 12)
    .accessibilityHidden(true)
  }
}
