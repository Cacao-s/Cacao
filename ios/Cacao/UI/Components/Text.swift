import SwiftUI

struct Note: View {
  @Environment(\.theme) private var theme
  let text: String

  init(_ text: String) { self.text = text }

  var body: some View {
    Text(text)
      .font(.subheadline)
      .foregroundStyle(theme.colors.muted)
      .fixedSize(horizontal: false, vertical: true)
  }
}

struct SectionTitle: View {
  @Environment(\.theme) private var theme
  let text: String

  init(_ text: String) { self.text = text }

  var body: some View {
    Text(text)
      .font(.headline)
      .foregroundStyle(theme.colors.onSurface)
      .accessibilityAddTraits(.isHeader)
  }
}

struct ErrorText: View {
  @Environment(\.theme) private var theme
  let text: String?

  init(_ text: String?) { self.text = text }

  var body: some View {
    if let text {
      Label(text, systemImage: "exclamationmark.circle.fill")
        .font(.subheadline.weight(.medium))
        .foregroundStyle(theme.colors.danger)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("error")
    }
  }
}

struct EmptyNote: View {
  @Environment(\.theme) private var theme
  let text: String
  let icon: String

  var body: some View {
    VStack(spacing: 10) {
      Image(systemName: icon).font(.title).accessibilityHidden(true)
      Text(text).font(.subheadline).multilineTextAlignment(.center)
    }
    .foregroundStyle(theme.colors.muted)
    .frame(maxWidth: .infinity)
    .padding(.vertical, 28)
  }
}

/// One value VoiceOver reads as "label, amount".
struct Amount: View {
  @Environment(\.theme) private var theme
  let label: String
  let value: String
  let id: String
  var size: CGFloat = 26
  var style = Font.TextStyle.title2
  var color: Color?
  var labelColor: Color?
  var lock = false

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(spacing: 4) {
        Text(label).font(.footnote.weight(.medium))
        if lock { CuteLock(size: 14) }
      }
      .foregroundStyle(labelColor ?? color ?? theme.colors.muted)
      Text(value)
        .font(theme.display(size, relativeTo: style))
        .foregroundStyle(color ?? theme.colors.onSurface)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .contentTransition(.numericText())
        .animation(.snappy(duration: 0.3), value: value)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(label)
    .accessibilityValue(value)
    .accessibilityIdentifier(id)
  }
}
