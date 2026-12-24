import SwiftUI

struct Page<Content: View, Footer: View>: View {
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  @State private var typing = false
  let title: String
  var caption: String?
  var titleId = "page_title"
  @ViewBuilder let content: Content
  @ViewBuilder let footer: Footer

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        VStack(alignment: .leading, spacing: 4) {
          if let caption { Note(caption) }
          Text(title)
            .font(theme.display(30, relativeTo: .largeTitle))
            .foregroundStyle(theme.colors.onSurface)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(titleId)
        }
        content
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 20)
      .padding(.top, 4)
      .padding(.bottom, 28)
    }
    .scrollDismissesKeyboard(.interactively)
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if Footer.self != EmptyView.self {
        HStack(alignment: .top, spacing: 8) {
          VStack(spacing: 4) { footer }
          if typing { keyboardDone }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(theme.colors.background)
      } else if typing {
        keyboardDone
          .background(theme.colors.surface, in: .circle)
          .overlay { Circle().strokeBorder(theme.colors.outline) }
          .frame(maxWidth: .infinity, alignment: .trailing)
          .padding(.horizontal, 20)
          .padding(.bottom, 8)
      }
    }
    .background(theme.colors.background.ignoresSafeArea())
    .navigationTitle(title)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .principal) { Color.clear.accessibilityHidden(true) }
    }
    .onReceive(keyboard(UIResponder.keyboardWillShowNotification)) { _ in typing = true }
    .onReceive(keyboard(UIResponder.keyboardWillHideNotification)) { _ in typing = false }
  }

  private var keyboardDone: some View {
    Button {
      dismissKeyboard()
    } label: {
      Image(systemName: "keyboard.chevron.compact.down")
        .font(.title3.weight(.semibold))
        .frame(width: 54, height: 54)
    }
    .buttonStyle(.quiet)
    .accessibilityLabel(strings(.actionDone))
    .accessibilityIdentifier("keyboard_done")
  }

  private func keyboard(_ name: Notification.Name) -> NotificationCenter.Publisher {
    NotificationCenter.default.publisher(for: name)
  }
}

extension Page where Footer == EmptyView {
  init(
    title: String, caption: String? = nil, titleId: String = "page_title",
    @ViewBuilder content: () -> Content
  ) {
    self.init(
      title: title, caption: caption, titleId: titleId, content: content, footer: { EmptyView() })
  }
}

/// Two buttons side by side, stacked at the accessibility text sizes.
struct ButtonPair<Content: View>: View {
  @Environment(\.dynamicTypeSize) private var typeSize
  @ViewBuilder let content: Content

  var body: some View {
    let layout =
      typeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
    layout { content }
  }
}

@MainActor
func dismissKeyboard() {
  UIApplication.shared.sendAction(
    #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}
