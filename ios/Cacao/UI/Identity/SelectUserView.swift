import SwiftUI

struct SelectUserView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings

  var body: some View {
    Page(title: strings(.whoIsUsing)) {
      group(strings(.roleParent), model.parents)
      group(strings(.roleChild), model.children)
    }
  }

  @ViewBuilder private func group(_ label: String, _ members: [Member]) -> some View {
    if !members.isEmpty {
      SectionTitle(label).padding(.top, 8)
      LazyVGrid(
        columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 12
      ) {
        ForEach(members) { member in
          Button {
            model.select(member)
          } label: {
            VStack(spacing: 10) {
              Avatar(member: member, size: 64)
              HStack(spacing: 6) {
                Text(member.name)
                  .font(.title3.weight(.semibold))
                  .foregroundStyle(theme.colors.onSurface)
                  .lineLimit(1)
                if member.hasPassword { CuteLock(size: 18) }
              }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 136)
            .card()
          }
          .buttonStyle(.pressScale)
          .accessibilityLabel(member.name)
          .accessibilityHint(member.hasPassword ? strings(.familyHasPassword) : "")
          .accessibilityIdentifier("member_\(member.name)")
        }
      }
    }
  }
}
