import SwiftUI

struct GoalDetailView: View {
  private enum Form { case target, payout }

  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  @State private var form: Form?
  @State private var amount = ""
  @State private var error: String?
  @State private var askDelete = false
  let childId: String
  let goalId: String
  let parentId: String?

  var body: some View {
    if let view = model.goals(childId).first(where: { $0.id == goalId }) {
      Page(title: view.goal.name) {
        summary(view)
        ErrorText(error)
        if let form { formCard(form, view) } else { actions(view) }
      }
      .alert(strings(.goalDelete), isPresented: $askDelete) {
        Button(strings(.taskDelete), role: .destructive) {
          model.data.goals.delete(goalId)
          model.changed()
          model.back()
        }
        Button(strings(.actionCancel), role: .cancel) {}
      } message: {
        Text(strings(.goalDeleteBody))
      }
    } else {
      theme.colors.background.ignoresSafeArea()
    }
  }

  private func summary(_ view: GoalView) -> some View {
    let designated = view.progress?.designated ?? 0
    return VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .top) {
        Amount(
          label: strings(.goalTargetLabel), value: money(view.goal.targetAmount),
          id: "detail_target", size: 40, style: .largeTitle)
        Pill(text: strings(view.statusKey), highlighted: view.highlighted)
          .accessibilityIdentifier("detail_status")
      }
      ProgressTrack(fraction: view.fraction)
      VStack(alignment: .leading, spacing: 4) {
        if view.state.status == .inProgress, !view.achievable {
          Text(strings(.goalNeedMore, money(view.goal.targetAmount - view.saved)))
            .font(.body.weight(.semibold))
            .foregroundStyle(theme.colors.onSurface)
        }
        if designated > 0 { Note(strings(.goalDesignated, money(designated))) }
      }
    }
    .padding(20)
    .card(highlight: view.highlighted ? theme.colors.locked : nil)
  }

  @ViewBuilder private func actions(_ view: GoalView) -> some View {
    if view.achievable, parentId == nil {
      Button(strings(.goalConfirm)) {
        if model.data.goals.confirm(childId: childId, goalId: goalId) == .ok {
          model.celebration = .goalReached(view.goal.name)
        }
        model.changed()
      }
      .buttonStyle(.filled)
      .accessibilityIdentifier("goal_confirm")
    }
    if view.state.status == .achieved, parentId != nil {
      Button(strings(.goalPayout)) { open(.payout, view.state.lockedAmount) }
        .buttonStyle(.filled)
        .accessibilityIdentifier("goal_payout")
    }
    VStack(spacing: 0) {
      if view.state.status == .achieved {
        Button(strings(.goalRevert), systemImage: "arrow.uturn.backward") {
          _ = model.data.goals.revert(
            childId: childId, goalId: goalId, memberId: parentId ?? childId)
          model.changed()
        }
        .buttonStyle(.quiet)
        .accessibilityIdentifier("goal_revert")
      }
      if view.state.status == .inProgress {
        Button(strings(.goalChangeTarget), systemImage: "pencil") {
          open(.target, view.goal.targetAmount)
        }
        .buttonStyle(.quiet)
        .accessibilityIdentifier("goal_change_target")
      }
      Button(strings(.goalDelete), systemImage: "trash") { askDelete = true }
        .buttonStyle(.quietDestructive)
        .accessibilityIdentifier("goal_delete")
    }
    .frame(maxWidth: .infinity)
  }

  private func open(_ next: Form, _ value: Int) {
    amount = String(value)
    error = nil
    withAnimation(.snappy(duration: 0.25)) { form = next }
  }

  private func close() {
    dismissKeyboard()
    error = nil
    withAnimation(.snappy(duration: 0.25)) { form = nil }
  }

  private func formCard(_ form: Form, _ view: GoalView) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      Field(
        label: strings(form == .payout ? .goalPayoutAmount : .goalTargetLabel), text: $amount,
        id: form == .payout ? "goal_price" : "goal_new_target", kind: .amount(digits: 7),
        autofocus: true)
      Button(strings(form == .payout ? .goalPayout : .actionSave)) { save(form) }
        .buttonStyle(.filled)
        .accessibilityIdentifier(form == .payout ? "goal_payout_save" : "goal_target_save")
      Button(strings(.actionCancel), action: close)
        .buttonStyle(.quiet)
        .frame(maxWidth: .infinity)
    }
    .padding(16)
    .card()
    .onChange(of: amount) { error = nil }
  }

  private func save(_ form: Form) {
    let value = Int(amount) ?? 0
    let actor = parentId ?? childId
    let result =
      switch form {
      case .payout:
        model.data.goals.payout(childId: childId, goalId: goalId, amount: value, parentId: actor)
      case .target:
        model.data.goals.changeTarget(
          childId: childId, goalId: goalId, target: value, memberId: actor)
      }
    switch result {
    case .ok:
      model.changed()
      close()
    case .overLocked(let limit): error = strings(.goalPayoutOver, money(limit))
    default: error = strings(.amountInvalid)
    }
  }
}
