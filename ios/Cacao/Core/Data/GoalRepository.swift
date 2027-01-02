import Foundation
import GRDB

enum GoalResult: Equatable {
  case ok, notAllowed, invalidAmount
  case overLocked(Int)
}

struct GoalView: Identifiable, Equatable {
  let goal: Goal
  let state: GoalState
  let progress: GoalProgress?

  var id: String { goal.id }
  var achievable: Bool { state.status == .inProgress && progress?.achievable == true }
  var saved: Int {
    switch state.status {
    case .inProgress: (progress?.designated ?? 0) + (progress?.filled ?? 0)
    case .achieved: state.lockedAmount
    case .completed: goal.targetAmount
    }
  }
}

struct GoalRepository {
  let db: AppDatabase
  let ledger: LedgerRepository
  var clock = AppClock()

  static func states(_ db: Database, _ childId: String) throws -> [GoalState] {
    let voided = try Set(String.fetchAll(db, sql: "SELECT group_id FROM ledger_void"))
    let events = Dictionary(
      grouping: try GoalEvent.fetchAll(
        db,
        sql: """
          SELECT e.* FROM goal_event e JOIN goal g ON g.id = e.goal_id
          WHERE g.child_id = ? ORDER BY e.created_at, e.rowid
          """, arguments: [childId]), by: \.goalId)
    let goals = try Goal.fetchAll(
      db, sql: "SELECT * FROM goal WHERE child_id = ? ORDER BY priority, created_at",
      arguments: [childId])
    return goals.map { goal in
      let relevant = (events[goal.id] ?? []).filter { event in
        event.kind != "target_changed"
          && !(event.kind == "completed" && event.ledgerGroupId.map(voided.contains) == true)
      }
      let status: GoalStatus =
        switch relevant.last?.kind {
        case "confirmed": .achieved
        case "completed": .completed
        default: .inProgress
        }
      let locked =
        status == .achieved ? relevant.last { $0.kind == "confirmed" }?.amount ?? 0 : 0
      return GoalState(
        id: goal.id, target: goal.targetAmount, priority: goal.priority,
        fillEnabled: goal.fillEnabled, status: status, lockedAmount: locked,
        deleted: goal.deletedAt != nil)
    }
  }

  func views(_ childId: String) -> [GoalView] {
    db.read { try Self.views($0, childId) }
  }

  func view(_ childId: String, _ goalId: String) -> GoalView? {
    views(childId).first { $0.id == goalId }
  }

  private static func views(_ db: Database, _ childId: String) throws -> [GoalView] {
    let progress = try LedgerRepository.balances(db, childId).goals
    let states = Dictionary(uniqueKeysWithValues: try states(db, childId).map { ($0.id, $0) })
    return try Goal.fetchAll(
      db,
      sql:
        "SELECT * FROM goal WHERE child_id = ? AND deleted_at IS NULL ORDER BY priority, created_at",
      arguments: [childId]
    ).map { GoalView(goal: $0, state: states[$0.id]!, progress: progress[$0.id]) }
  }

  func create(childId: String, name: String, target: Int, createdBy: String) -> GoalResult {
    guard target > 0, !name.isBlank else { return .invalidAmount }
    let time = clock.timestamp()
    db.write { db in
      let last =
        try Double.fetchOne(
          db, sql: "SELECT MAX(priority) FROM goal WHERE child_id = ? AND deleted_at IS NULL",
          arguments: [childId]) ?? 0
      try db.execute(
        sql: """
          INSERT INTO goal(id, child_id, name, target_amount, priority, fill_enabled, created_by,
            created_at, updated_at)
          VALUES (?, ?, ?, ?, ?, 1, ?, ?, ?)
          """, arguments: [newId(), childId, name.trimmed, target, last + 1, createdBy, time, time])
    }
    return .ok
  }

  func confirm(childId: String, goalId: String) -> GoalResult {
    change(childId, goalId) { db, view in
      guard view.achievable else { return .notAllowed }
      try event(db, goalId, "confirmed", amount: view.goal.targetAmount, memberId: childId)
      return .ok
    }
  }

  func revert(childId: String, goalId: String, memberId: String) -> GoalResult {
    change(childId, goalId) { db, view in
      guard view.state.status == .achieved else { return .notAllowed }
      try event(db, goalId, "reverted", memberId: memberId)
      return .ok
    }
  }

  func changeTarget(childId: String, goalId: String, target: Int, memberId: String) -> GoalResult {
    guard target > 0 else { return .invalidAmount }
    return change(childId, goalId) { db, view in
      guard view.state.status == .inProgress else { return .notAllowed }
      try db.execute(
        sql: "UPDATE goal SET target_amount = ?, updated_at = ? WHERE id = ?",
        arguments: [target, clock.timestamp(), goalId])
      try event(db, goalId, "target_changed", amount: target, memberId: memberId)
      return .ok
    }
  }

  func setFill(_ goalId: String, _ enabled: Bool) {
    db.write {
      try $0.execute(
        sql: "UPDATE goal SET fill_enabled = ?, updated_at = ? WHERE id = ?",
        arguments: [enabled, clock.timestamp(), goalId])
    }
  }

  func reorder(childId: String, goalIds: [String]) {
    db.write { db in
      let current = try String.fetchAll(
        db, sql: "SELECT id FROM goal WHERE child_id = ? AND deleted_at IS NULL",
        arguments: [childId])
      guard Set(current) == Set(goalIds), current.count == goalIds.count else { return }
      for (index, id) in goalIds.enumerated() {
        try db.execute(
          sql: "UPDATE goal SET priority = ?, updated_at = ? WHERE id = ?",
          arguments: [Double(index + 1), clock.timestamp(), id])
      }
    }
  }

  func delete(_ goalId: String) {
    let time = clock.timestamp()
    db.write {
      try $0.execute(
        sql: "UPDATE goal SET deleted_at = ?, updated_at = ? WHERE id = ?",
        arguments: [time, time, goalId])
    }
  }

  func payout(childId: String, goalId: String, amount: Int, parentId: String, note: String? = nil)
    -> GoalResult
  {
    guard amount > 0 else { return .invalidAmount }
    return change(childId, goalId) { db, view in
      guard view.state.status == .achieved else { return .notAllowed }
      guard amount <= view.state.lockedAmount else { return .overLocked(view.state.lockedAmount) }
      let group = try ledger.payoutForGoal(
        db, childId: childId, amount: amount, recordedBy: parentId, note: note ?? view.goal.name,
        goalId: goalId)
      try event(db, goalId, "completed", amount: amount, groupId: group, memberId: parentId)
      return .ok
    }
  }

  private func change(
    _ childId: String, _ goalId: String, _ body: (Database, GoalView) throws -> GoalResult
  ) -> GoalResult {
    db.write { db in
      guard let view = try Self.views(db, childId).first(where: { $0.id == goalId }) else {
        return .notAllowed
      }
      return try body(db, view)
    }
  }

  private func event(
    _ db: Database, _ goalId: String, _ kind: String, amount: Int? = nil, groupId: String? = nil,
    memberId: String
  ) throws {
    try db.execute(
      sql: """
        INSERT INTO goal_event(id, goal_id, kind, amount, ledger_group_id, member_id, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        """, arguments: [newId(), goalId, kind, amount, groupId, memberId, clock.timestamp()])
  }
}
