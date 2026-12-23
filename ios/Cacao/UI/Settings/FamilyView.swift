import SwiftUI

struct FamilyView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  @State private var editor: MemberEditor.Mode?
  @State private var shownCode: String?
  let parentId: String

  var body: some View {
    Page(title: strings(.familyTitle)) {
      if let shownCode { codeCard(shownCode) }
      section(.roleParent, .parent, add: .familyAddParent, id: "family_add_parent")
      section(.roleElder, .elder, add: .familyAddElder, id: "family_add_elder")
      section(.roleChild, .child, add: .familyAddChild, id: "family_add_child")
      Button(strings(.familyRegenerateRecovery), systemImage: "key") {
        withAnimation(.snappy) { shownCode = model.data.members.regenerateRecovery(parentId) }
      }
      .buttonStyle(.quiet)
      .accessibilityIdentifier("family_regenerate")
    }
    .sheet(item: $editor) { mode in
      MemberEditor(mode: mode, parentId: parentId) { code in
        if let code { shownCode = code }
      }
    }
  }

  private func codeCard(_ code: String) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      SectionTitle(strings(.recoveryTitle))
      Note(strings(.recoveryBody))
      RecoveryCodeText(code: code)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
      Button(strings(.recoveryConfirm)) { withAnimation(.snappy) { shownCode = nil } }
        .buttonStyle(.outlined)
        .accessibilityIdentifier("recovery_close")
    }
    .padding(16)
    .card(highlight: theme.colors.locked)
  }

  @ViewBuilder private func section(_ label: StringKey, _ role: Role, add: StringKey, id: String)
    -> some View
  {
    let people = model.members.filter { $0.role == role }
    SectionTitle(strings(label)).padding(.top, 8)
    VStack(alignment: .leading, spacing: 0) {
      if people.isEmpty {
        Note(strings(.familyEmpty)).padding(.top, 14)
      }
      ForEach(people) { member in
        row(member)
        Divider()
      }
      Button(strings(add)) { editor = .add(role) }
        .buttonStyle(.quiet)
        .accessibilityIdentifier(id)
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 4)
    .card()
  }

  private func row(_ member: Member) -> some View {
    HStack(spacing: 12) {
      Avatar(member: member, size: 40)
      VStack(alignment: .leading, spacing: 2) {
        Text(member.name)
          .font(.body.weight(.semibold))
          .foregroundStyle(theme.colors.onSurface)
          .accessibilityIdentifier("family_\(member.name)")
        if let detail = detail(member) {
          Text(detail)
            .font(.footnote)
            .foregroundStyle(theme.colors.muted)
            .accessibilityIdentifier(
              member.role == .elder ? "elder_side_\(member.name)" : "detail_\(member.name)")
        }
        if member.role == .child, member.hasPassword {
          Button(strings(.familyClearChildPassword)) {
            model.data.members.setChildPassword(member.id, nil)
            model.changed()
          }
          .buttonStyle(.quiet)
          .accessibilityIdentifier("family_clear_pw_\(member.name)")
        }
      }
      Spacer(minLength: 4)
      if member.role == .elder {
        Button(strings(.elderChangeSide)) { editor = .side(member) }
          .buttonStyle(.quiet)
          .accessibilityIdentifier("elder_change_\(member.name)")
      }
      Button(strings(.familyRename)) { editor = .rename(member) }
        .buttonStyle(.quiet)
        .accessibilityIdentifier("family_rename_\(member.name)")
    }
    .padding(.vertical, 8)
  }

  private func detail(_ member: Member) -> String? {
    switch member.role {
    case .parent: nil
    case .elder:
      model.elderSides[member.id].map { strings(.elderSideOf, model.name($0)) }
        ?? strings(.elderSideNone)
    case .child:
      strings.joined([
        member.birthday.map(strings.date),
        strings(member.hasPassword ? .familyHasPassword : .familyNoPassword),
      ])
    }
  }
}

struct MemberEditor: View {
  enum Mode: Identifiable, Hashable {
    case add(Role)
    case rename(Member)
    case side(Member)

    var id: Self { self }
  }

  @Environment(AppModel.self) private var model
  @Environment(\.strings) private var strings
  @Environment(\.dismiss) private var dismiss
  @State private var name = ""
  @State private var birthday = ""
  @State private var pin = ""
  @State private var confirm = ""
  @State private var error: StringKey?
  let mode: Mode
  let parentId: String
  let finished: (_ recoveryCode: String?) -> Void

  var body: some View {
    NavigationStack {
      form
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(strings(.actionCancel)) { dismiss() }
          }
        }
    }
    .presentationDetents([.medium, .large])
    .presentationDragIndicator(.visible)
  }

  @ViewBuilder private var form: some View {
    switch mode {
    case .side(let member):
      Page(title: strings(.elderChangeSideTitle, member.name)) {
        FlowLayout {
          ForEach(model.parents) { parent in
            Chip(
              text: strings(.elderSideOf, parent.name),
              selected: parent.id == model.elderSides[member.id],
              id: "elder_side_pick_\(parent.name)"
            ) {
              model.data.members.setElderSide(elderId: member.id, parentId: parent.id)
              finish(nil)
            }
          }
        }
      }
    case .rename(let member):
      Page(title: strings(.familyRename)) {
        Field(
          label: strings(.childNameLabel), text: $name, id: "rename_input", kind: .name,
          autofocus: true)
        ErrorText(error.map { strings($0) })
      } footer: {
        Button(strings(.actionSave)) {
          if model.data.members.rename(member.id, to: name) {
            finish(nil)
          } else {
            error = .nameRequired
          }
        }
        .buttonStyle(.filled)
        .accessibilityIdentifier("rename_save")
      }
      .onAppear { name = member.name }
    case .add(let role):
      Page(title: strings(title(role))) {
        Field(
          label: strings(.childNameLabel), text: $name, id: "add_name", kind: .name,
          autofocus: true)
        if role == .child {
          Field(
            label: strings(.childBirthdayLabel), text: $birthday, id: "add_birthday", kind: .date)
        }
        if role == .parent {
          Field(label: strings(.pinLabel), text: $pin, id: "add_pin", kind: .pin)
          Field(
            label: strings(.pinConfirmLabel), text: $confirm, id: "add_pin_confirm", kind: .pin)
        }
        ErrorText(error.map { strings($0) })
      } footer: {
        Button(strings(.actionSave)) { add(role) }
          .buttonStyle(.filled)
          .accessibilityIdentifier("add_save")
      }
    }
  }

  private func title(_ role: Role) -> StringKey {
    switch role {
    case .parent: .familyAddParent
    case .elder: .familyAddElder
    case .child: .familyAddChild
    }
  }

  private func add(_ role: Role) {
    let date = DateInput.parseBirthday(birthday, today: model.clock.today())
    error =
      if name.isBlank {
        .nameRequired
      } else {
        switch role {
        case .child: date == nil ? .birthdayInvalid : nil
        case .parent: pinProblem(pin, confirm)
        case .elder: nil
        }
      }
    guard error == nil else { return }
    let members = model.data.members
    switch role {
    case .parent: finish(members.createParent(name: name, pin: pin).recoveryCode)
    case .elder:
      _ = members.createElder(name: name, parentId: parentId)
      finish(nil)
    case .child:
      if let date { _ = members.createChild(name: name, birthday: date) }
      finish(nil)
    }
  }

  private func finish(_ code: String?) {
    model.changed()
    finished(code)
    dismiss()
  }
}
