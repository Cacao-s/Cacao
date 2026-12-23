import SwiftUI

struct TasksView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.strings) private var strings
  @State private var openId: String?
  let parentId: String
  let childId: String?

  var body: some View {
    let tasks = model.pendingTasks(childId)
    let proposals = model.proposals(childId)
    Page(title: strings(.parentTasks)) {
      if tasks.isEmpty, proposals.isEmpty {
        EmptyNote(text: strings(.ledgerEmpty), icon: "checklist")
      }
      if !proposals.isEmpty { Note(strings(.taskProposalsSection)) }
      ForEach(proposals) { proposal in
        ProposalCard(proposal: proposal, parentId: parentId, openId: $openId)
      }
      if !proposals.isEmpty, !tasks.isEmpty { SectionTitle(strings(.tasksTitle)).padding(.top, 8) }
      ForEach(tasks) { task in
        TaskCard(task: task, openId: $openId)
      }
    }
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Button(strings(.taskNew)) { model.open(.newTask(parent: parentId, child: childId)) }
          .fixedSize()
          .accessibilityIdentifier("task_new")
      }
    }
  }
}

private struct ProposalCard: View {
  @Environment(AppModel.self) private var model
  @Environment(\.strings) private var strings
  @State private var reward = ""
  @State private var issuerId = ""
  @State private var error: StringKey?
  let proposal: TaskProposal
  let parentId: String
  @Binding var openId: String?

  var body: some View {
    let child = model.name(proposal.childId)
    VStack(alignment: .leading, spacing: 10) {
      TaskHeading(
        title: proposal.title, detail: strings.joined([strings(.taskFor, child), money(0)]),
        id: "proposal_\(proposal.title)_\(child)")
      if openId == proposal.id {
        Field(
          label: strings(.taskRewardLabel), text: $reward, id: "proposal_reward",
          kind: .amount(digits: 6), autofocus: true)
        MemberChips(
          label: strings(.taskIssuerLabel), members: model.givers, selection: [issuerId],
          idPrefix: "proposal_issuer_"
        ) { issuerId = $0 }
        ErrorText(error.map { strings($0) })
        Button(strings(.actionSave), action: save)
          .buttonStyle(.filled)
          .accessibilityIdentifier("proposal_save")
        Button(strings(.actionCancel)) { openId = nil }
          .buttonStyle(.quiet)
          .frame(maxWidth: .infinity)
      } else {
        HStack(spacing: 20) {
          Button(strings(.taskSetReward)) {
            reward = ""
            issuerId = parentId
            error = nil
            openId = proposal.id
          }
          .buttonStyle(.quiet)
          .accessibilityIdentifier("proposal_price_\(proposal.title)")
          Button(strings(.taskDelete)) {
            model.data.tasks.deleteProposal(proposal.id)
            model.changed()
          }
          .buttonStyle(.quietDestructive)
          .accessibilityIdentifier("proposal_delete_\(proposal.title)")
        }
      }
    }
    .padding(.horizontal, 16)
    .padding(.top, 16)
    .padding(.bottom, openId == proposal.id ? 12 : 4)
    .frame(maxWidth: .infinity, alignment: .leading)
    .card()
  }

  private func save() {
    let result = model.data.tasks.price(proposal.id, reward: Int(reward) ?? 0, issuerId: issuerId)
    guard result == .ok else {
      error = .amountInvalid
      return
    }
    dismissKeyboard()
    openId = nil
    model.changed()
  }
}

private struct TaskCard: View {
  @Environment(AppModel.self) private var model
  @Environment(\.strings) private var strings
  @State private var title = ""
  @State private var childId = ""
  @State private var reward = ""
  @State private var issuerId = ""
  @State private var error: StringKey?
  let task: ChoreTask
  @Binding var openId: String?

  var body: some View {
    let child = model.name(task.childId)
    let editing = openId == task.id
    VStack(alignment: .leading, spacing: 10) {
      TaskHeading(
        title: task.title,
        detail:
          strings.joined([
            strings(.taskFor, child),
            strings(.taskBy, model.name(task.issuerId), money(task.rewardAmount)),
          ]),
        id: "ptask_\(task.title)_\(child)")
      if editing {
        Field(label: strings(.taskTitleLabel), text: $title, id: "task_edit_title")
        MemberChips(
          label: strings(.taskChildLabel), members: model.children, selection: [childId],
          idPrefix: "task_edit_child_"
        ) { childId = $0 }
        Field(
          label: strings(.amountLabel), text: $reward, id: "task_edit_amount",
          kind: .amount(digits: 6))
        MemberChips(
          label: strings(.taskIssuerLabel), members: model.givers, selection: [issuerId],
          idPrefix: "task_edit_issuer_"
        ) { issuerId = $0 }
        ErrorText(error.map { strings($0) })
        Button(strings(.actionSave), action: save)
          .buttonStyle(.filled)
          .accessibilityIdentifier("task_edit_save")
        Button(strings(.actionCancel)) { openId = nil }
          .buttonStyle(.quiet)
          .frame(maxWidth: .infinity)
      } else {
        HStack(spacing: 20) {
          Button(strings(.taskEdit), action: edit)
            .buttonStyle(.quiet)
            .accessibilityIdentifier("task_edit_\(task.title)_\(child)")
          Button(strings(.taskDelete)) {
            _ = model.data.tasks.delete(task.id)
            model.changed()
          }
          .buttonStyle(.quietDestructive)
          .accessibilityIdentifier("task_delete_\(task.title)_\(child)")
        }
      }
    }
    .padding(.horizontal, 16)
    .padding(.top, 16)
    .padding(.bottom, editing ? 12 : 4)
    .frame(maxWidth: .infinity, alignment: .leading)
    .card()
  }

  private func edit() {
    title = task.title
    childId = task.childId
    reward = String(task.rewardAmount)
    issuerId = task.issuerId
    error = nil
    openId = task.id
  }

  private func save() {
    let result = model.data.tasks.update(
      task.id, title: title, childId: childId, reward: Int(reward) ?? 0, issuerId: issuerId)
    guard result == .ok else {
      error = .amountInvalid
      return
    }
    dismissKeyboard()
    openId = nil
    model.changed()
  }
}

private struct TaskHeading: View {
  @Environment(\.theme) private var theme
  let title: String
  let detail: String
  let id: String

  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(title).font(.title3.weight(.bold)).foregroundStyle(theme.colors.onSurface)
      Note(detail)
    }
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier(id)
  }
}

struct NewTaskView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.strings) private var strings
  @State private var title = ""
  @State private var reward = ""
  @State private var issuerId: String
  @State private var picked: Set<String>
  @State private var error: StringKey?
  let parentId: String

  init(parentId: String, childId: String?) {
    self.parentId = parentId
    _issuerId = State(initialValue: parentId)
    _picked = State(initialValue: Set([childId].compactMap(\.self)))
  }

  var body: some View {
    Page(title: strings.title(.taskNew)) {
      Field(label: strings(.taskTitleLabel), text: $title, id: "task_title", autofocus: true)
      Field(
        label: strings(.taskRewardLabel), text: $reward, id: "task_reward", kind: .amount(digits: 6)
      )
      MemberChips(
        label: strings(.taskChildrenLabel), members: model.children, selection: picked,
        idPrefix: "task_child_"
      ) { picked.formSymmetricDifference([$0]) }
      MemberChips(
        label: strings(.taskIssuerLabel), members: model.givers, selection: [issuerId],
        idPrefix: "task_issuer_"
      ) { issuerId = $0 }
      ErrorText(error.map { strings($0) })
    } footer: {
      Button(strings(.actionSave)) {
        let result = model.data.tasks.create(
          title: title, reward: Int(reward) ?? 0, issuerId: issuerId,
          childIds: model.children.map(\.id).filter(picked.contains), createdBy: parentId)
        guard result == .ok else {
          error = .taskNeedFields
          return
        }
        dismissKeyboard()
        model.changed()
        model.back()
      }
      .buttonStyle(.filled)
      .accessibilityIdentifier("task_save")
    }
  }
}
