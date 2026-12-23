import SwiftUI

struct ChildTasksView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  @State private var idea = ""
  let childId: String

  var body: some View {
    let pending = model.pendingTasks(childId)
    let proposals = model.proposals(childId)
    let done = model.completedTasks(childId)
    Page(title: strings(.tasksTitle)) {
      if pending.isEmpty, proposals.isEmpty {
        EmptyNote(text: strings(.taskPendingEmpty), icon: "checklist")
      } else {
        Note(strings(.taskHint))
      }
      ForEach(pending) { task in
        HStack(spacing: 12) {
          heading(
            task.title,
            strings(.taskBy, model.name(task.issuerId), money(task.rewardAmount)),
            id: "task_\(task.title)")
          Button(strings(.actionDone)) { model.open(.pin(.verifyTask(taskId: task.id))) }
            .buttonStyle(.pill)
            .accessibilityLabel("\(strings(.actionDone))、\(task.title)")
            .accessibilityIdentifier("task_done_\(task.title)")
        }
        .padding(16)
        .card()
      }
      ForEach(proposals) { proposal in
        heading(
          proposal.title, strings(.taskProposalWaiting), id: "child_proposal_\(proposal.title)"
        )
        .padding(16)
        .card()
      }
      proposeForm
      if !done.isEmpty { SectionTitle(strings(.taskDoneSection)).padding(.top, 8) }
      LazyVStack(spacing: 10) {
        ForEach(done) { task in
          HStack(spacing: 12) {
            Image(systemName: "checkmark")
              .font(.footnote.weight(.bold))
              .foregroundStyle(theme.colors.onSecondary)
              .frame(width: 28, height: 28)
              .background(theme.colors.secondary, in: .circle)
              .accessibilityHidden(true)
            Text(task.title).foregroundStyle(theme.colors.muted)
            Spacer(minLength: 8)
            Text("+\(money(task.rewardAmount))")
              .font(theme.display(18, relativeTo: .body))
              .foregroundStyle(theme.colors.onSurface)
          }
          .padding(.horizontal, 14)
          .padding(.vertical, 12)
          .card(radius: theme.shape.radius * 0.7)
          .accessibilityElement(children: .combine)
          .accessibilityIdentifier("task_completed_\(task.title)")
        }
      }
    }
  }

  private var proposeForm: some View {
    VStack(alignment: .leading, spacing: 12) {
      Field(label: strings(.taskProposeLabel), text: $idea, id: "child_propose_title")
        .onChange(of: idea) { _, new in if new.count > 40 { idea = String(new.prefix(40)) } }
      Button(strings(.taskProposeSave)) {
        guard model.data.tasks.propose(childId: childId, title: idea) == .ok else { return }
        idea = ""
        dismissKeyboard()
        model.changed()
      }
      .buttonStyle(.outlined)
      .disabled(idea.isBlank)
      .accessibilityIdentifier("child_propose_save")
    }
    .padding(.top, 8)
  }

  private func heading(_ title: String, _ detail: String, id: String) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(title).font(.title3.weight(.bold)).foregroundStyle(theme.colors.onSurface)
      Note(detail)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier(id)
  }
}
