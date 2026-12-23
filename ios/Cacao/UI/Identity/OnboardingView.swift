import SwiftUI

struct OnboardingView: View {
  private enum Step { case welcome, parent, recovery, child }

  @Environment(AppModel.self) private var model
  @Environment(\.strings) private var strings
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var step = Step.welcome
  @State private var recoveryCode = ""

  var body: some View {
    Group {
      switch step {
      case .welcome:
        WelcomeView { go(.parent) }
      case .parent:
        PinForm(title: strings(.parentSetupTitle), asksName: true) { name, pin in
          recoveryCode = model.data.members.createParent(name: name, pin: pin).recoveryCode
          model.changed()
          go(.recovery)
        }
        .toolbar {
          ToolbarItem(placement: .topBarLeading) {
            Button(strings(.back), systemImage: "chevron.left") { go(.welcome) }
              .accessibilityIdentifier("onboarding_back")
          }
        }
      case .recovery:
        RecoveryCodeView(
          title: strings(.recoveryTitle), message: strings(.recoveryBody), code: recoveryCode
        ) { go(.child) }
      case .child:
        FirstChildForm()
      }
    }
    .transition(
      reduceMotion ? .opacity : .asymmetric(insertion: .push(from: .trailing), removal: .opacity)
    )
    .id(step)
  }

  private func go(_ next: Step) {
    dismissKeyboard()
    withAnimation(.snappy(duration: 0.35)) { step = next }
  }
}

private struct WelcomeView: View {
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  @State private var importer = ImportFlow()
  let start: () -> Void

  var body: some View {
    VStack(spacing: 12) {
      Spacer()
      SproutingBean()
      Text(verbatim: "Cacao")
        .font(theme.display(46, relativeTo: .largeTitle))
        .foregroundStyle(theme.colors.primary)
        .padding(.top, 12)
      Text(strings(.onboardingWelcome))
        .font(.title3)
        .foregroundStyle(theme.colors.muted)
        .multilineTextAlignment(.center)
      Spacer()
      ErrorText(importer.message(strings))
      Button(strings(.onboardingNewFamily), action: start)
        .buttonStyle(.filled)
        .accessibilityIdentifier("onboarding_new")
      Button(strings(.onboardingRestore)) { importer.picking = true }
        .buttonStyle(.quiet)
        .accessibilityIdentifier("onboarding_restore")
    }
    .padding(.horizontal, 24)
    .padding(.bottom, 8)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(theme.colors.background.ignoresSafeArea())
    .importsBackup(importer)
  }
}

struct PinForm: View {
  @Environment(\.strings) private var strings
  @State private var name = ""
  @State private var pin = ""
  @State private var confirm = ""
  @State private var error: StringKey?
  let title: String
  let asksName: Bool
  let done: (_ name: String, _ pin: String) -> Void

  var body: some View {
    Page(title: title) {
      Note(strings(.parentSetupBody))
      if asksName {
        Field(label: strings(.parentNameLabel), text: $name, id: "parent_name", kind: .name)
      }
      Field(label: strings(.pinLabel), text: $pin, id: "pin_new", kind: .pin)
      Field(label: strings(.pinConfirmLabel), text: $confirm, id: "pin_confirm", kind: .pin)
      ErrorText(error.map { strings($0) })
    } footer: {
      Button(strings(.actionNext)) {
        error =
          asksName && name.isBlank ? .nameRequired : pinProblem(pin, confirm)
        if error == nil { done(name, pin) }
      }
      .buttonStyle(.filled)
      .accessibilityIdentifier("parent_next")
    }
  }
}

func pinProblem(_ pin: String, _ confirm: String) -> StringKey? {
  if pin.count != 4 { return .pinNeed4Digits }
  return pin == confirm ? nil : .pinMismatch
}

struct RecoveryCodeView: View {
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  @State private var saved = false
  let title: String
  let message: String
  let code: String
  let done: () -> Void

  var body: some View {
    Page(title: title) {
      Note(message)
      RecoveryCodeText(code: code)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .card()
      CheckRow(text: strings(.recoveryConfirm), isOn: $saved, id: "recovery_saved")
    } footer: {
      Button(strings(.actionNext), action: done)
        .buttonStyle(.filled)
        .disabled(!saved)
        .accessibilityIdentifier("recovery_next")
    }
  }
}

struct RecoveryCodeText: View {
  @Environment(\.theme) private var theme
  let code: String

  var body: some View {
    Text(code)
      .font(theme.display(26))
      .tracking(1)
      .foregroundStyle(theme.colors.onSurface)
      .lineLimit(1)
      .minimumScaleFactor(0.6)
      .padding(.horizontal, 12)
      .accessibilityLabel(code)
      .speechSpellsOutCharacters()
      .accessibilityIdentifier("recovery_code")
  }
}

private struct FirstChildForm: View {
  @Environment(AppModel.self) private var model
  @Environment(\.strings) private var strings
  @State private var name = ""
  @State private var birthday = ""
  @State private var error: StringKey?

  var body: some View {
    Page(title: strings(.childSetupTitle)) {
      Field(label: strings(.childNameLabel), text: $name, id: "child_name", kind: .name)
      Field(
        label: strings(.childBirthdayLabel), text: $birthday, id: "child_birthday", kind: .date)
      ErrorText(error.map { strings($0) })
    } footer: {
      Button(strings(.actionDone)) {
        let date = DateInput.parseBirthday(birthday, today: model.clock.today())
        error = name.isBlank ? .nameRequired : date == nil ? .birthdayInvalid : nil
        guard error == nil, let date else { return }
        _ = model.data.members.createChild(name: name, birthday: date)
        dismissKeyboard()
        model.changed()
        model.finishOnboarding()
      }
      .buttonStyle(.filled)
      .accessibilityIdentifier("child_done")
    }
  }
}
