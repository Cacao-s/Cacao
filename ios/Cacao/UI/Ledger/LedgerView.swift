import SwiftUI

struct LedgerView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.strings) private var strings
  @State private var pendingVoid: LedgerEntry?
  @State private var error: StringKey?
  let parentId: String
  let childId: String

  var body: some View {
    let entries = model.entries(childId).filter { $0.account == .savings }
    Page(title: strings(.ledgerTitle)) {
      ErrorText(error.map { strings($0) })
      if entries.isEmpty {
        EmptyNote(text: strings(.ledgerEmpty), icon: "list.bullet.rectangle")
      } else {
        Note(strings(.walletParentHint))
      }
      LazyVStack(spacing: 10) {
        ForEach(entries) { entry in
          EntryRow(entry: entry, id: "entry_\(entry.note ?? entry.kind)_\(entry.amount)") {
            pendingVoid = entry
          }
        }
      }
    }
    .confirmsVoid($pendingVoid) { entry in
      let result = model.data.ledger.voidGroup(entry.groupId, voidedBy: parentId)
      error = result == .ok ? nil : .voidNegative
      model.changed()
    }
  }
}

struct EntryRow: View {
  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  let entry: LedgerEntry
  let id: String
  var onVoid: (() -> Void)?

  var body: some View {
    if let onVoid, !entry.voided {
      row
        .contextMenu {
          Button(strings(.actionVoid), systemImage: "xmark.bin", role: .destructive, action: onVoid)
        }
        .accessibilityAction(named: strings(.actionVoid), onVoid)
    } else {
      row
    }
  }

  private var row: some View {
    HStack(spacing: 12) {
      Image(systemName: entry.amount > 0 ? "arrow.down.left" : "arrow.up.right")
        .font(.subheadline.weight(.bold))
        .foregroundStyle(entry.amount > 0 ? theme.colors.onSecondary : theme.colors.muted)
        .frame(width: 36, height: 36)
        .background(
          entry.amount > 0 ? theme.colors.secondary : theme.colors.background, in: .circle
        )
        .opacity(entry.voided ? 0.4 : 1)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 3) {
        Text(title)
          .font(.body.weight(.medium))
          .strikethrough(entry.voided)
          .foregroundStyle(entry.voided ? theme.colors.muted : theme.colors.onSurface)
        Text(detail).font(.footnote).foregroundStyle(theme.colors.muted)
      }
      Spacer(minLength: 8)
      Text((entry.amount > 0 ? "+" : "−") + money(abs(entry.amount)).dropFirst())
        .font(theme.display(19, relativeTo: .body))
        .strikethrough(entry.voided)
        .foregroundStyle(entry.voided ? theme.colors.muted : theme.colors.onSurface)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 12)
    .card(radius: theme.shape.radius * 0.7)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier(id)
  }

  private var title: String {
    strings.joined([entry.sourceId.map(model.name), entry.note ?? strings(kindKey)])
  }

  private var detail: String {
    strings.joined([
      strings.date(entry.occurredOn), entry.message.map(strings.quote),
      entry.voided ? strings(.ledgerVoided) : nil,
    ])
  }

  private var kindKey: StringKey { StringKey(rawValue: "kind_\(entry.kind)") ?? .kindIncomeOnetime }
}

private struct VoidConfirmation: ViewModifier {
  @Environment(\.strings) private var strings
  @Binding var entry: LedgerEntry?
  let confirm: (LedgerEntry) -> Void

  func body(content: Content) -> some View {
    content.alert(
      strings(.voidConfirmTitle), isPresented: Binding(present: $entry), presenting: entry
    ) { entry in
      Button(strings(.actionVoid), role: .destructive) { confirm(entry) }
      Button(strings(.actionCancel), role: .cancel) {}
    } message: { _ in
      Text(strings(.voidConfirmBody))
    }
  }
}

extension View {
  func confirmsVoid(_ entry: Binding<LedgerEntry?>, confirm: @escaping (LedgerEntry) -> Void)
    -> some View
  {
    modifier(VoidConfirmation(entry: entry, confirm: confirm))
  }
}

extension Binding where Value == Bool {
  init<T: Sendable>(present item: Binding<T?>) {
    self.init(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
  }
}

struct WalletView: View {
  private enum Form { case expense, calibrate }

  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  @State private var form: Form?
  @State private var amount = ""
  @State private var note = ""
  @State private var error: StringKey?
  @State private var pendingVoid: LedgerEntry?
  let childId: String
  let parentId: String?

  var body: some View {
    let entries = model.entries(childId).filter { $0.account == .wallet }
    Page(
      title: parentId == nil
        ? strings(.walletTitle) : strings(.walletTitleChild, model.name(childId))
    ) {
      Amount(
        label: strings(.walletLeft), value: money(model.balances(childId).wallet),
        id: "wallet_balance", size: 44, style: .largeTitle
      )
      .padding(20)
      .card()
      if let form {
        formCard(form)
      } else {
        ButtonPair {
          Button(strings(.walletAddExpense)) { open(.expense) }
            .buttonStyle(.filled)
            .accessibilityIdentifier("wallet_expense")
          Button(strings(.walletCalibrate)) { open(.calibrate) }
            .buttonStyle(.outlined)
            .accessibilityIdentifier("wallet_calibrate")
        }
      }
      Note(strings(parentId == nil ? .walletHint : .walletParentHint))
      LazyVStack(spacing: 10) {
        ForEach(entries) { entry in
          EntryRow(
            entry: entry, id: "wallet_entry_\(entry.note ?? entry.kind)_\(entry.amount)",
            onVoid: parentId == nil ? nil : { pendingVoid = entry })
        }
      }
    }
    .confirmsVoid($pendingVoid) { entry in
      _ = model.data.ledger.voidGroup(entry.groupId, voidedBy: parentId ?? childId)
      model.changed()
    }
  }

  private func open(_ next: Form) {
    amount = ""
    note = ""
    error = nil
    withAnimation(.snappy(duration: 0.25)) { form = next }
  }

  private func close() {
    dismissKeyboard()
    withAnimation(.snappy(duration: 0.25)) { form = nil }
  }

  private func formCard(_ form: Form) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      Field(
        label: strings(form == .expense ? .amountLabel : .walletCalibrateLabel), text: $amount,
        id: form == .expense ? "expense_amount" : "calibrate_amount", kind: .amount(digits: 6),
        autofocus: true)
      if form == .expense {
        Field(label: strings(.payoutNoteLabel), text: $note, id: "expense_note")
      }
      ErrorText(error.map { strings($0) })
      Button(strings(.actionSave)) { save(form) }
        .buttonStyle(.filled)
        .accessibilityIdentifier(form == .expense ? "expense_save" : "calibrate_save")
      Button(strings(.actionCancel), action: close)
        .buttonStyle(.quiet)
        .frame(maxWidth: .infinity)
    }
    .padding(16)
    .card()
    .onChange(of: amount) { error = nil }
  }

  private func save(_ form: Form) {
    let actor = parentId ?? childId
    let ledger = model.data.ledger
    let result: LedgerResult =
      switch (form, Int(amount)) {
      case (.expense, let value):
        ledger.addWalletExpense(childId: childId, amount: value ?? 0, recordedBy: actor, note: note)
      case (.calibrate, let value?):
        ledger.calibrateWallet(childId: childId, actual: value, recordedBy: actor)
      case (.calibrate, nil): .invalidAmount
      }
    guard result == .ok else {
      error = .amountInvalid
      return
    }
    model.changed()
    close()
  }
}
