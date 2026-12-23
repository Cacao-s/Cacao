import SwiftUI

extension GoalView {
  var statusKey: StringKey {
    switch state.status {
    case .completed: .goalCompleted
    case .achieved: .goalAchieved
    case .inProgress: achievable ? .goalAchievable : .goalInProgress
    }
  }

  var highlighted: Bool { state.status == .achieved || achievable }
  var fraction: Double { Double(saved) / Double(max(goal.targetAmount, 1)) }
}

struct GoalsView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.strings) private var strings
  let childId: String
  let parentId: String?

  var body: some View {
    let goals = model.goals(childId)
    Page(title: strings(.goalsTitle)) {
      if goals.isEmpty {
        EmptyNote(text: strings(.goalsEmpty), icon: "target")
        Button(strings(.goalNew)) { model.open(.newGoal(child: childId, parent: parentId)) }
          .buttonStyle(.filled)
          .accessibilityIdentifier("goal_new")
      } else {
        Note(strings(.goalsHint))
        GoalList(goals: goals, childId: childId, parentId: parentId)
      }
    }
    .toolbar {
      if !goals.isEmpty {
        ToolbarItem(placement: .topBarTrailing) {
          Button(strings(.goalNew)) { model.open(.newGoal(child: childId, parent: parentId)) }
            .fixedSize()
            .accessibilityIdentifier("goal_new")
        }
      }
    }
  }
}

private struct GoalList: View {
  @Environment(AppModel.self) private var model
  @State private var order: [String] = []
  @State private var dragging: String?
  @State private var offset: CGFloat = 0
  @State private var consumed: CGFloat = 0
  @State private var heights: [String: CGFloat] = [:]
  let goals: [GoalView]
  let childId: String
  let parentId: String?

  private let gap: CGFloat = 14

  var body: some View {
    let byId = Dictionary(uniqueKeysWithValues: goals.map { ($0.id, $0) })
    VStack(spacing: gap) {
      ForEach(current.compactMap { byId[$0] }) { view in
        let lifted = dragging == view.id
        GoalCard(view: view, childId: childId, parentId: parentId) {
          handle(view)
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { heights[view.id] = $0 }
        .scaleEffect(lifted ? 1.02 : 1)
        .offset(y: lifted ? offset : 0)
        .zIndex(lifted ? 1 : 0)
      }
    }
    .sensoryFeedback(.selection, trigger: order)
  }

  private var current: [String] { order.isEmpty ? goals.map(\.id) : order }

  private func handle(_ view: GoalView) -> some View {
    Image(systemName: "line.3.horizontal")
      .font(.title3)
      .frame(width: 48, height: 44)
      .contentShape(.rect)
      .gesture(
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
          .onChanged { drag(view.id, $0.translation.height) }
          .onEnded { _ in drop() }
      )
      .accessibilityElement()
      .accessibilityLabel(view.goal.name)
      .accessibilityIdentifier("goal_drag_\(view.goal.name)")
      .accessibilityActions { moves(view.id) }
  }

  @ViewBuilder private func moves(_ id: String) -> some View {
    GoalMoveButtons(order: current, id: id) { save($0) }
  }

  private func drag(_ id: String, _ translation: CGFloat) {
    if dragging != id {
      order = goals.map(\.id)
      consumed = 0
      withAnimation(.snappy(duration: 0.15)) { dragging = id }
    }
    offset = translation - consumed
    guard let from = order.firstIndex(of: id) else { return }
    let to = offset > 0 ? from + 1 : from - 1
    guard order.indices.contains(to), let height = heights[order[to]] else { return }
    let step = height + gap
    guard abs(offset) > step / 2 else { return }
    let direction: CGFloat = to > from ? 1 : -1
    withAnimation(.snappy(duration: 0.2)) { order.swapAt(from, to) }
    consumed += step * direction
    offset = translation - consumed
  }

  private func drop() {
    let settled = order
    withAnimation(.snappy(duration: 0.2)) {
      dragging = nil
      offset = 0
    }
    save(settled)
  }

  private func save(_ ids: [String]) {
    if ids != goals.map(\.id) {
      model.data.goals.reorder(childId: childId, goalIds: ids)
      model.changed()
    }
    order = []
  }
}

private struct GoalMoveButtons: View {
  @Environment(\.strings) private var strings
  let order: [String]
  let id: String
  let save: ([String]) -> Void

  var body: some View {
    if let index = order.firstIndex(of: id) {
      if index > 0 { Button(strings(.goalMoveUp)) { move(index, index - 1) } }
      if index < order.count - 1 { Button(strings(.goalMoveDown)) { move(index, index + 1) } }
    }
  }

  private func move(_ from: Int, _ to: Int) {
    var next = order
    next.swapAt(from, to)
    save(next)
  }
}

private struct GoalCard<Handle: View>: View {
  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  let view: GoalView
  let childId: String
  let parentId: String?
  @ViewBuilder let handle: Handle

  var body: some View {
    let goal = view.goal
    VStack(alignment: .leading, spacing: 4) {
      Button {
        model.open(.goalDetail(child: childId, goal: goal.id, parent: parentId))
      } label: {
        VStack(alignment: .leading, spacing: 12) {
          HStack(spacing: 8) {
            Text(goal.name)
              .font(.title3.weight(.bold))
              .foregroundStyle(theme.colors.onSurface)
              .multilineTextAlignment(.leading)
            if view.state.status == .achieved { CuteLock(size: 20) }
            Spacer(minLength: 8)
            Pill(text: strings(view.statusKey), highlighted: view.highlighted)
          }
          ProgressTrack(fraction: view.fraction)
        }
        .padding([.horizontal, .top], 16)
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("goal_\(goal.name)")
      HStack(spacing: 4) {
        Text("\(money(view.saved)) / \(money(goal.targetAmount))")
          .font(theme.display(16, .semibold, relativeTo: .callout))
          .foregroundStyle(theme.colors.muted)
          .lineLimit(1)
          .minimumScaleFactor(0.7)
          .accessibilityIdentifier("goal_saved_\(goal.name)")
        Spacer(minLength: 4)
        if view.state.status == .inProgress { fillToggle }
        handle.foregroundStyle(theme.colors.muted)
      }
      .padding(.leading, 16)
      .padding(.trailing, 4)
      .padding(.bottom, 6)
    }
    .card(highlight: view.highlighted ? theme.colors.locked : nil)
  }

  private var fillToggle: some View {
    let goal = view.goal
    return Button {
      model.data.goals.setFill(goal.id, !goal.fillEnabled)
      model.changed()
    } label: {
      Label(
        strings(.goalFill), systemImage: goal.fillEnabled ? "checkmark.square.fill" : "square"
      )
      .font(.footnote.weight(.medium))
      .foregroundStyle(goal.fillEnabled ? theme.colors.primary : theme.colors.muted)
      .frame(minHeight: 44)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(goal.fillEnabled ? .isSelected : [])
    .accessibilityIdentifier("goal_fill_\(goal.name)")
  }
}

struct NewGoalView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.strings) private var strings
  @State private var name = ""
  @State private var target = ""
  @State private var error: StringKey?
  let childId: String
  let parentId: String?

  var body: some View {
    Page(title: strings.title(.goalNew)) {
      Field(label: strings(.goalNameLabel), text: $name, id: "goal_name", autofocus: true)
      Field(
        label: strings(.goalTargetLabel), text: $target, id: "goal_target", kind: .amount(digits: 7)
      )
      ErrorText(error.map { strings($0) })
    } footer: {
      Button(strings(.actionSave)) {
        guard !name.isBlank else {
          error = .nameRequired
          return
        }
        let result = model.data.goals.create(
          childId: childId, name: name, target: Int(target) ?? 0, createdBy: parentId ?? childId)
        guard result == .ok else {
          error = .amountInvalid
          return
        }
        dismissKeyboard()
        model.changed()
        model.back()
      }
      .buttonStyle(.filled)
      .accessibilityIdentifier("goal_save")
    }
  }
}
