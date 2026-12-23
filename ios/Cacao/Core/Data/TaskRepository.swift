import Foundation
import GRDB

enum TaskResult: Equatable { case ok, invalid, alreadyDone }

struct TaskRepository {
  let db: AppDatabase
  let ledger: LedgerRepository
  var clock = AppClock()

  private static let open = """
    SELECT t.* FROM task t WHERE t.deleted_at IS NULL
      AND NOT EXISTS (SELECT 1 FROM task_completion c WHERE c.task_id = t.id)
    """

  func create(
    title: String, reward: Int, issuerId: String, childIds: [String], createdBy: String
  ) -> TaskResult {
    guard !title.isBlank, reward > 0, !childIds.isEmpty else { return .invalid }
    db.write { db in
      let batch = newId()
      for childId in Set(childIds) {
        try insert(
          db, batch: batch, childId: childId, title: title.trimmed, reward: reward,
          issuerId: issuerId, createdBy: createdBy)
      }
    }
    return .ok
  }

  func pending(childId: String? = nil) -> [ChoreTask] {
    db.read {
      try ChoreTask.fetchAll(
        $0, sql: Self.open + " AND (? IS NULL OR t.child_id = ?) ORDER BY t.created_at",
        arguments: [childId, childId])
    }
  }

  func completed(childId: String) -> [ChoreTask] {
    db.read {
      try ChoreTask.fetchAll(
        $0,
        sql: """
          SELECT t.* FROM task t JOIN task_completion c ON c.task_id = t.id
          WHERE t.child_id = ? ORDER BY c.completed_at DESC
          """, arguments: [childId])
    }
  }

  func task(_ id: String) -> ChoreTask? {
    db.read { try ChoreTask.fetchOne($0, sql: "SELECT * FROM task WHERE id = ?", arguments: [id]) }
  }

  func complete(_ taskId: String, verifiedBy: String) -> TaskResult {
    change(taskId) { db, task in
      let group = try ledger.addTaskReward(
        db, childId: task.childId, amount: task.rewardAmount, issuerId: task.issuerId,
        verifiedBy: verifiedBy, title: task.title)
      try db.execute(
        sql: """
          INSERT INTO task_completion(id, task_id, verified_by, ledger_group_id, completed_at)
          VALUES (?, ?, ?, ?, ?)
          """, arguments: [newId(), taskId, verifiedBy, group, clock.timestamp()])
    }
  }

  func update(_ taskId: String, title: String, childId: String, reward: Int, issuerId: String)
    -> TaskResult
  {
    guard !title.isBlank, reward > 0 else { return .invalid }
    return change(taskId) { db, _ in
      try db.execute(
        sql: """
          UPDATE task SET title = ?, child_id = ?, reward_amount = ?, issuer_id = ?, updated_at = ?
          WHERE id = ?
          """, arguments: [title.trimmed, childId, reward, issuerId, clock.timestamp(), taskId])
    }
  }

  func delete(_ taskId: String) -> TaskResult {
    change(taskId) { db, _ in try softDelete(db, "task", taskId) }
  }

  func propose(childId: String, title: String) -> TaskResult {
    guard !title.isBlank else { return .invalid }
    let time = clock.timestamp()
    db.write {
      try $0.execute(
        sql: """
          INSERT INTO task_proposal(id, child_id, title, created_at, updated_at)
          VALUES (?, ?, ?, ?, ?)
          """, arguments: [newId(), childId, title.trimmed, time, time])
    }
    return .ok
  }

  func proposals(childId: String? = nil) -> [TaskProposal] {
    db.read {
      try TaskProposal.fetchAll(
        $0,
        sql: """
          SELECT * FROM task_proposal WHERE deleted_at IS NULL AND (? IS NULL OR child_id = ?)
          ORDER BY created_at
          """, arguments: [childId, childId])
    }
  }

  func price(_ proposalId: String, reward: Int, issuerId: String) -> TaskResult {
    guard reward > 0 else { return .invalid }
    return db.write { db in
      guard
        let proposal = try TaskProposal.fetchOne(
          db, sql: "SELECT * FROM task_proposal WHERE id = ?", arguments: [proposalId]),
        proposal.deletedAt == nil
      else { return .invalid }
      try insert(
        db, batch: newId(), childId: proposal.childId, title: proposal.title, reward: reward,
        issuerId: issuerId, createdBy: proposal.childId)
      try softDelete(db, "task_proposal", proposalId)
      return .ok
    }
  }

  func deleteProposal(_ proposalId: String) {
    db.write { try softDelete($0, "task_proposal", proposalId) }
  }

  private func change(_ taskId: String, _ body: (Database, ChoreTask) throws -> Void) -> TaskResult
  {
    db.write { db in
      guard
        let task = try ChoreTask.fetchOne(
          db, sql: "SELECT * FROM task WHERE id = ?", arguments: [taskId]), task.deletedAt == nil
      else { return .invalid }
      let done = try Bool.fetchOne(
        db, sql: "SELECT EXISTS (SELECT 1 FROM task_completion WHERE task_id = ?)",
        arguments: [taskId])
      guard done == false else { return .alreadyDone }
      try body(db, task)
      return .ok
    }
  }

  private func insert(
    _ db: Database, batch: String, childId: String, title: String, reward: Int, issuerId: String,
    createdBy: String
  ) throws {
    let time = clock.timestamp()
    try db.execute(
      sql: """
        INSERT INTO task(id, batch_id, child_id, title, reward_amount, issuer_id, created_by,
          created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
        """, arguments: [newId(), batch, childId, title, reward, issuerId, createdBy, time, time])
  }

  private func softDelete(_ db: Database, _ table: String, _ id: String) throws {
    let time = clock.timestamp()
    try db.execute(
      sql: "UPDATE \(table) SET deleted_at = ?, updated_at = ? WHERE id = ?",
      arguments: [time, time, id])
  }
}
