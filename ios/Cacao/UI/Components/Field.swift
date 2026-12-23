import SwiftUI

struct Field: View {
  enum Kind: Equatable {
    case text, name, code, password
    case amount(digits: Int)
    case digits(Int)
    case date
    case pin
  }

  @Environment(\.theme) private var theme
  @FocusState private var focused: Bool
  let label: String
  @Binding var text: String
  let id: String
  var kind = Kind.text
  var autofocus = false

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(label)
        .font(.subheadline.weight(.medium))
        .foregroundStyle(theme.colors.onSurface)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityHidden(true)
      HStack(spacing: 6) {
        if case .amount = kind {
          Text("$")
            .font(theme.display(24))
            .foregroundStyle(theme.colors.muted)
            .accessibilityHidden(true)
        }
        input
          .font(font)
          .foregroundStyle(theme.colors.onSurface)
          .focused($focused)
          .accessibilityLabel(label)
          .accessibilityIdentifier(id)
      }
      .padding(.horizontal, 16)
      .frame(minHeight: 54)
      .background(theme.colors.surface, in: shape)
      .overlay {
        shape.strokeBorder(
          focused ? theme.colors.primary : theme.colors.muted.opacity(0.7),
          lineWidth: focused ? max(theme.shape.border, 2) : max(theme.shape.border, 1))
      }
      .contentShape(shape)
      .onTapGesture { focused = true }
    }
    .onChange(of: text) { _, new in
      let clean = filtered(new)
      if clean != new { text = clean }
    }
    .onAppear { if autofocus { focused = true } }
  }

  @ViewBuilder private var input: some View {
    switch kind {
    case .pin:
      SecureField("", text: $text)
        .keyboardType(.numberPad)
        .textContentType(.oneTimeCode)
    case .password:
      SecureField("", text: $text).textContentType(.oneTimeCode)
    case .amount, .digits:
      TextField("", text: $text).keyboardType(.numberPad)
    case .date:
      TextField("", text: $text).keyboardType(.numbersAndPunctuation)
    case .code:
      TextField("", text: $text)
        .textInputAutocapitalization(.characters)
        .autocorrectionDisabled()
    case .name:
      TextField("", text: $text).autocorrectionDisabled()
    case .text:
      TextField("", text: $text)
    }
  }

  private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 14, style: .continuous) }

  private var font: Font {
    switch kind {
    case .amount: theme.display(28)
    case .digits, .date, .pin, .code: theme.display(20, .medium)
    case .text, .name, .password: .body
    }
  }

  private func filtered(_ value: String) -> String {
    switch kind {
    case .amount(let digits), .digits(let digits):
      String(value.filter { $0.isASCII && $0.isNumber }.prefix(digits))
    case .pin: String(value.filter { $0.isASCII && $0.isNumber }.prefix(4))
    case .date: String(value.prefix(10))
    default: value
    }
  }
}

struct CheckRow: View {
  @Environment(\.theme) private var theme
  let text: String
  @Binding var isOn: Bool
  let id: String

  var body: some View {
    Button {
      isOn.toggle()
    } label: {
      HStack(spacing: 12) {
        Image(systemName: isOn ? "checkmark.square.fill" : "square")
          .font(.title2)
          .foregroundStyle(isOn ? theme.colors.primary : theme.colors.muted)
          .contentTransition(.symbolEffect(.replace))
        Text(text)
          .font(.body)
          .foregroundStyle(theme.colors.onSurface)
          .multilineTextAlignment(.leading)
        Spacer(minLength: 0)
      }
      .frame(minHeight: 48)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isOn ? .isSelected : [])
    .accessibilityIdentifier(id)
  }
}
