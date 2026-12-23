import SwiftUI

struct PinView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  @State private var wrong = false
  @State private var tries = 0
  @State private var wait = 0
  let purpose: PinPurpose

  var body: some View {
    ScrollView {
      VStack(spacing: 24) {
        if let member {
          Avatar(member: member, size: 72)
        } else {
          CuteLock(size: 64)
        }
        VStack(spacing: 8) {
          Text(title)
            .font(theme.display(24))
            .foregroundStyle(theme.colors.onSurface)
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
          ErrorText(message ?? " ")
            .opacity(message == nil ? 0 : 1)
            .accessibilityHidden(message == nil)
        }
        PinPad(enabled: wait == 0, onChange: { wrong = false }) { pin in
          let ok = model.submit(pin, for: purpose)
          wrong = !ok
          tries += 1
          return ok
        }
        .frame(maxWidth: 340)
        if case .parent(let id) = purpose {
          Button(strings(.pinForgot)) { model.open(.forgotPin(parent: id)) }
            .buttonStyle(.quiet)
            .accessibilityIdentifier("pin_forgot")
        }
      }
      .padding(24)
      .frame(maxWidth: .infinity)
    }
    .scrollBounceBehavior(.basedOnSize)
    .background(theme.colors.background.ignoresSafeArea())
    .navigationBarTitleDisplayMode(.inline)
    .task(id: tries) {
      repeat {
        wait = model.secondsToWait(purpose.limiterKey)
        guard wait > 0 else { return }
        try? await Task.sleep(for: .seconds(1))
      } while !Task.isCancelled
    }
  }

  private var member: Member? {
    switch purpose {
    case .parent(let id), .child(let id): model.member(id)
    default: nil
    }
  }

  private var title: String {
    switch purpose {
    case .parent(let id): strings(.pinTitleParent, model.name(id))
    case .anyParent: strings(.pinTitleAnyParent)
    case .child(let id): strings(.pinTitleChild, model.name(id))
    case .verifyTask(let id): strings(.taskVerifyTitle, model.data.tasks.task(id)?.title ?? "")
    }
  }

  private var message: String? {
    if wait > 0 { return strings(.pinWaitSeconds, wait) }
    return wrong ? strings(.pinWrong) : nil
  }
}

struct ForgotPinView: View {
  private enum Step { case choose, helperPin, recovery, newPin, newCode }

  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  @State private var step: Step?
  @State private var helper: (id: String, pin: String)?
  @State private var recoveryInput = ""
  @State private var newCode = ""
  @State private var error: StringKey?
  @State private var tries = 0
  @State private var wait = 0
  let parentId: String

  private var others: [Member] { model.parents.filter { $0.id != parentId } }

  var body: some View {
    content
      .task(id: tries) {
        repeat {
          wait = model.secondsToWait(limiterKey)
          guard wait > 0 else { return }
          try? await Task.sleep(for: .seconds(1))
        } while !Task.isCancelled
      }
  }

  private var limiterKey: String { "forgot_\(parentId)" }

  @ViewBuilder private var content: some View {
    switch step ?? (others.isEmpty ? .recovery : .choose) {
    case .choose:
      Page(title: strings(.forgotTitle)) {
        Button(strings(.forgotByParent)) { step = .helperPin }
          .buttonStyle(.filled)
          .accessibilityIdentifier("forgot_by_parent")
        Button(strings(.forgotByRecovery)) { step = .recovery }
          .buttonStyle(.outlined)
          .accessibilityIdentifier("forgot_by_recovery")
      }
    case .helperPin:
      Page(title: strings(.forgotByParent)) {
        ErrorText(message)
        PinPad(enabled: wait == 0, onChange: { error = nil }) { pin in
          let match = model.attempt(limiterKey) {
            others.first { model.data.members.verifyPin($0.id, pin) }
          }
          tries += 1
          guard let match else {
            error = .pinWrong
            return false
          }
          helper = (match.id, pin)
          step = .newPin
          return true
        }
        .frame(maxWidth: 340)
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
      }
    case .recovery:
      Page(title: strings(.forgotByRecovery)) {
        Field(
          label: strings(.recoveryInputLabel), text: $recoveryInput, id: "recovery_input",
          kind: .code)
        ErrorText(message)
      } footer: {
        Button(strings(.actionNext)) {
          let ok = model.attempt(limiterKey) {
            model.data.members.verifyRecovery(parentId, recoveryInput) ? true : nil
          }
          tries += 1
          error = ok == nil ? .recoveryWrong : nil
          if ok != nil { step = .newPin }
        }
        .buttonStyle(.filled)
        .disabled(recoveryInput.isBlank || wait > 0)
        .accessibilityIdentifier("recovery_input_next")
      }
      .onChange(of: recoveryInput) { error = nil }
    case .newPin:
      PinForm(title: strings(.newPinTitle), asksName: false) { _, pin in
        let members = model.data.members
        let code =
          if let helper {
            members.resetPin(parentId, helperId: helper.id, helperPin: helper.pin, newPin: pin)
          } else {
            members.resetPin(parentId, recoveryInput: recoveryInput, newPin: pin)
          }
        guard let code else {
          error = .recoveryWrong
          step = .recovery
          return
        }
        dismissKeyboard()
        newCode = code
        model.changed()
        step = .newCode
      }
    case .newCode:
      RecoveryCodeView(
        title: strings(.newRecoveryTitle), message: strings(.newRecoveryBody), code: newCode
      ) { model.path = [] }
      .navigationBarBackButtonHidden()
    }
  }

  private var message: String? {
    wait > 0 ? strings(.pinWaitSeconds, wait) : error.map { strings($0) }
  }
}

struct ChildPasswordView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.strings) private var strings
  @State private var pin = ""
  @State private var confirm = ""
  @State private var error: StringKey?
  let childId: String

  var body: some View {
    Page(title: strings(.childPasswordTitle)) {
      Field(label: strings(.pinLabel), text: $pin, id: "child_pw_new", kind: .pin)
      Field(label: strings(.pinConfirmLabel), text: $confirm, id: "child_pw_confirm", kind: .pin)
      ErrorText(error.map { strings($0) })
    } footer: {
      Button(strings(.actionDone)) {
        error = pinProblem(pin, confirm)
        guard error == nil else { return }
        model.data.members.setChildPassword(childId, pin)
        dismissKeyboard()
        model.changed()
        model.back()
      }
      .buttonStyle(.filled)
      .accessibilityIdentifier("child_pw_done")
    }
  }
}
