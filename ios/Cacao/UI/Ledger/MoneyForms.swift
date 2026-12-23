import SwiftUI

struct AddIncomeView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  @State private var amount = ""
  @State private var sourceId: String
  @State private var note = ""
  @State private var message = ""
  @State private var cashToWallet = false
  @State private var goalId: String?
  @State private var addingElder = false
  @State private var elderName = ""
  @State private var error: StringKey?
  let parentId: String
  let childId: String

  init(parentId: String, childId: String) {
    self.parentId = parentId
    self.childId = childId
    _sourceId = State(initialValue: parentId)
  }

  var body: some View {
    Page(title: strings(.incomeTitle, model.name(childId))) {
      Field(
        label: strings(.amountLabel), text: $amount, id: "income_amount", kind: .amount(digits: 7),
        autofocus: true)
      ErrorText(error.map { strings($0) })
      ChipGroup(label: strings(.incomeSourceLabel)) {
        ForEach(model.givers) { giver in
          Chip(text: giver.name, selected: giver.id == sourceId, id: "source_\(giver.name)") {
            sourceId = giver.id
          }
        }
        if !addingElder {
          Button(strings(.incomeAddElder)) { addingElder = true }
            .buttonStyle(.quiet)
            .padding(.horizontal, 8)
            .accessibilityIdentifier("add_elder")
        }
      }
      if addingElder { elderForm }
      if !openGoals.isEmpty {
        ChipGroup(label: strings(.goalDesignateLabel)) {
          Chip(
            text: strings(.goalDesignateNone), selected: goalId == nil, id: "designate_none"
          ) { goalId = nil }
          ForEach(openGoals) { view in
            Chip(
              text: view.goal.name, selected: goalId == view.id, id: "designate_\(view.goal.name)"
            ) { goalId = view.id }
          }
        }
      }
      Field(label: strings(.noteLabel), text: $note, id: "income_note")
      Field(label: strings(.messageLabel), text: $message, id: "income_message")
      CheckRow(text: strings(.cashToWallet), isOn: $cashToWallet, id: "income_cash")
    } footer: {
      Button(strings(.actionSave), action: save)
        .buttonStyle(.filled)
        .accessibilityIdentifier("income_save")
    }
    .onChange(of: amount) { error = nil }
  }

  private var openGoals: [GoalView] {
    model.goals(childId).filter { $0.state.status == .inProgress }
  }

  private var elderForm: some View {
    VStack(alignment: .leading, spacing: 12) {
      Field(
        label: strings(.elderNameLabel), text: $elderName, id: "elder_name", kind: .name,
        autofocus: true)
      Button(strings(.actionSave)) {
        sourceId = model.data.members.createElder(name: elderName, parentId: parentId)
        model.changed()
        addingElder = false
        elderName = ""
      }
      .buttonStyle(.outlined)
      .disabled(elderName.isBlank)
      .accessibilityIdentifier("elder_save")
    }
    .padding(16)
    .card()
  }

  private func save() {
    let result = model.data.ledger.addIncome(
      childId: childId, amount: Int(amount) ?? 0, sourceId: sourceId, recordedBy: parentId,
      note: note, message: message, goalId: goalId, cashToWallet: cashToWallet)
    guard result == .ok else {
      error = .amountInvalid
      return
    }
    dismissKeyboard()
    model.changed()
    model.back()
  }
}

struct PayoutView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  @State private var amount = ""
  @State private var note = ""
  @State private var error: String?
  let parentId: String
  let childId: String

  var body: some View {
    let available = model.balances(childId).available
    Page(title: strings(.payoutTitle, model.name(childId))) {
      Amount(label: strings(.available), value: money(available), id: "payout_available")
        .padding(16)
        .card()
      Field(
        label: strings(.amountLabel), text: $amount, id: "payout_amount", kind: .amount(digits: 7),
        autofocus: true)
      ErrorText(error)
      Field(label: strings(.payoutNoteLabel), text: $note, id: "payout_note")
      Note(strings(.payoutToWallet, model.name(childId)))
    } footer: {
      Button(strings(.actionPayout)) {
        switch model.data.ledger.payout(
          childId: childId, amount: Int(amount) ?? 0, recordedBy: parentId, note: note)
        {
        case .ok:
          dismissKeyboard()
          model.changed()
          model.back()
        case .overAvailable(let limit): error = strings(.payoutOver, money(limit))
        default: error = strings(.amountInvalid)
        }
      }
      .buttonStyle(.filled)
      .accessibilityIdentifier("payout_save")
    }
    .onChange(of: amount) { error = nil }
  }
}
