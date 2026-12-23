import SwiftUI

struct Chip: View {
  @Environment(\.theme) private var theme
  let text: String
  let selected: Bool
  let id: String
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Text(text)
        .font(.callout.weight(.medium))
        .padding(.horizontal, 16)
        .frame(minWidth: 44, minHeight: 44)
        .foregroundStyle(selected ? theme.colors.onPrimary : theme.colors.onSurface)
        .background(selected ? theme.colors.primary : theme.colors.surface, in: .capsule)
        .overlay {
          Capsule().strokeBorder(
            selected && theme.shape.border == 0 ? theme.colors.primary : theme.colors.outline,
            lineWidth: max(theme.shape.border, 1))
        }
    }
    .buttonStyle(.pressScale)
    .accessibilityAddTraits(selected ? .isSelected : [])
    .accessibilityIdentifier(id)
  }
}

struct MemberChips: View {
  let label: String
  let members: [Member]
  let selection: Set<String>
  let idPrefix: String
  let pick: (String) -> Void

  var body: some View {
    ChipGroup(label: label) {
      ForEach(members) { member in
        Chip(
          text: member.name, selected: selection.contains(member.id),
          id: "\(idPrefix)\(member.name)"
        ) { pick(member.id) }
      }
    }
  }
}

struct ChipGroup<Content: View>: View {
  @Environment(\.theme) private var theme
  let label: String
  @ViewBuilder let content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(label)
        .font(.subheadline.weight(.medium))
        .foregroundStyle(theme.colors.onSurface)
      FlowLayout(spacing: 8) { content }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(label)
  }
}

struct FlowLayout: Layout {
  var spacing: CGFloat = 8

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let rows = arrange(subviews, width: proposal.width ?? .infinity)
    return CGSize(
      width: proposal.width ?? rows.map(\.width).max() ?? 0,
      height: rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0)))
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    var y = bounds.minY
    for row in arrange(subviews, width: bounds.width) {
      var x = bounds.minX
      for (index, size) in row.items {
        subviews[index].place(
          at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
        x += size.width + spacing
      }
      y += row.height + spacing
    }
  }

  private struct Row {
    var items: [(Int, CGSize)] = []
    var width: CGFloat = 0
    var height: CGFloat = 0
  }

  private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
    var rows = [Row()]
    for (index, view) in subviews.enumerated() {
      let ideal = view.sizeThatFits(.unspecified)
      let size = CGSize(width: min(ideal.width, width), height: ideal.height)
      let next = rows[rows.count - 1].width + (rows[rows.count - 1].items.isEmpty ? 0 : spacing)
      if next + size.width > width, !rows[rows.count - 1].items.isEmpty { rows.append(Row()) }
      let last = rows.count - 1
      rows[last].width += (rows[last].items.isEmpty ? 0 : spacing) + size.width
      rows[last].height = max(rows[last].height, size.height)
      rows[last].items.append((index, size))
    }
    return rows
  }
}
