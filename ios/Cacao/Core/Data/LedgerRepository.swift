import Foundation
import GRDB

struct Growth: Equatable {
  var saved: Int
  var tasksDone: Int
  var goalsDone: Int
}

func ageYear(birthday: LocalDate, age: Int) -> (from: LocalDate, to: LocalDate) {
  (birthday.adding(years: age), birthday.adding(years: age + 1))
}

enum LedgerResult: Equatable {
  case ok
  case overAvailable(Int)
  case wouldGoNegative, invalidAmount
}

struct LedgerRepository {
  let db: AppDatabase
  var clock = AppClock()

  func balances(_ childId: String) -> Balances {
    db.read { try Self.balances($0, childId) }
  }

  static func balances(_ db: Database, _ childId: String) throws -> Balances {
    let sums = try LedgerSum.fetchAll(
      db,
      sql: """
        SELECT account, kind, goal_id, SUM(amount) AS amount FROM ledger_entry
        WHERE child_id = ? AND group_id NOT IN (SELECT group_id FROM ledger_void)
        GROUP BY account, kind, goal_id
        """, arguments: [childId])
    return BalanceCalculator.calculate(
      lines: sums.map {
        LedgerLine(
          groupId: "", account: $0.account, kind: $0.kind, amount: $0.amount, goalId: $0.goalId)
      },
      voidedGroups: [], goals: try GoalRepository.states(db, childId))
  }

  func entries(_ childId: String, _ account: Account? = nil) -> [LedgerEntry] {
    db.read {
      try LedgerEntry.fetchAll(
        $0,
        sql: """
          SELECT e.*, EXISTS (SELECT 1 FROM ledger_void v WHERE v.group_id = e.group_id) AS voided
          FROM ledger_entry e WHERE e.child_id = ? AND e.account IN (?, ?)
          ORDER BY e.occurred_on DESC, e.created_at DESC, e.rowid DESC
          """,
        arguments: [
          childId, (account ?? .savings).rawValue, (account ?? .wallet).rawValue,
        ])
    }
  }

  func latestGift(_ childId: String) -> LedgerEntry? {
    db.read {
      try LedgerEntry.fetchOne(
        $0,
        sql: """
          SELECT e.*, 0 AS voided FROM ledger_entry e
          WHERE e.child_id = ? AND e.account = 'savings' AND e.kind LIKE 'income_%'
            AND e.source_id IS NOT NULL
            AND NOT EXISTS (SELECT 1 FROM ledger_void v WHERE v.group_id = e.group_id)
          ORDER BY e.occurred_on DESC, e.created_at DESC, e.rowid DESC LIMIT 1
          """, arguments: [childId])
    }
  }

  func addIncome(
    childId: String, amount: Int, sourceId: String, recordedBy: String, note: String? = nil,
    message: String? = nil, goalId: String? = nil, cashToWallet: Bool = false
  ) -> LedgerResult {
    guard amount > 0 else { return .invalidAmount }
    db.write { db in
      let group = newId()
      try insert(
        db, group, childId, .savings, "income_onetime", amount, sourceId: sourceId, goalId: goalId,
        note: note, message: message, recordedBy: recordedBy)
      if cashToWallet {
        try movePayout(db, group, childId, amount, goalId: nil, note: note, recordedBy: recordedBy)
      }
    }
    return .ok
  }

  func payout(childId: String, amount: Int, recordedBy: String, note: String? = nil)
    -> LedgerResult
  {
    guard amount > 0 else { return .invalidAmount }
    return db.write { db in
      let available = try Self.balances(db, childId).available
      guard amount <= available else { return .overAvailable(available) }
      try movePayout(
        db, newId(), childId, amount, goalId: nil, note: note, recordedBy: recordedBy)
      return .ok
    }
  }

  func addWalletExpense(childId: String, amount: Int, recordedBy: String, note: String?)
    -> LedgerResult
  {
    guard amount > 0 else { return .invalidAmount }
    db.write {
      try insert(
        $0, newId(), childId, .wallet, "wallet_expense", -amount, note: note,
        recordedBy: recordedBy)
    }
    return .ok
  }

  func calibrateWallet(childId: String, actual: Int, recordedBy: String) -> LedgerResult {
    guard actual >= 0 else { return .invalidAmount }
    db.write { db in
      let difference = actual - (try Self.balances(db, childId).wallet)
      guard difference != 0 else { return }
      try insert(
        db, newId(), childId, .wallet, "wallet_adjustment", difference, recordedBy: recordedBy)
    }
    return .ok
  }

  func growth(_ childId: String, from: LocalDate, to: LocalDate) -> Growth {
    let arguments: StatementArguments = [childId, from.description, to.description]
    return db.read { db in
      Growth(
        saved: try Int.fetchOne(
          db,
          sql: """
            SELECT COALESCE(SUM(amount), 0) FROM ledger_entry
            WHERE child_id = ? AND account = 'savings' AND kind LIKE 'income_%'
              AND occurred_on >= ? AND occurred_on < ?
              AND group_id NOT IN (SELECT group_id FROM ledger_void)
            """, arguments: arguments) ?? 0,
        tasksDone: try Int.fetchOne(
          db,
          sql: """
            SELECT COUNT(*) FROM task_completion c JOIN task t ON t.id = c.task_id
            WHERE t.child_id = ? AND substr(c.completed_at, 1, 10) >= ?
              AND substr(c.completed_at, 1, 10) < ?
            """, arguments: arguments) ?? 0,
        goalsDone: try Int.fetchOne(
          db,
          sql: """
            SELECT COUNT(DISTINCT e.goal_id) FROM goal_event e JOIN goal g ON g.id = e.goal_id
            WHERE g.child_id = ? AND e.kind = 'completed'
              AND substr(e.created_at, 1, 10) >= ? AND substr(e.created_at, 1, 10) < ?
              AND (e.ledger_group_id IS NULL
                OR e.ledger_group_id NOT IN (SELECT group_id FROM ledger_void))
            """, arguments: arguments) ?? 0)
    }
  }

  func voidGroup(_ groupId: String, voidedBy: String) -> LedgerResult {
    db.write { db in
      let rows = try Row.fetchAll(
        db, sql: "SELECT child_id, account, amount FROM ledger_entry WHERE group_id = ?",
        arguments: [groupId])
      guard let childId: String = rows.first?["child_id"] else { return .ok }
      let savings = rows.filter { $0["account"] == "savings" }.reduce(0) {
        $0 + ($1["amount"] as Int)
      }
      guard try Self.balances(db, childId).savings - savings >= 0 else { return .wouldGoNegative }
      try db.execute(
        sql: "INSERT INTO ledger_void(id, group_id, voided_by, created_at) VALUES (?, ?, ?, ?)",
        arguments: [newId(), groupId, voidedBy, clock.timestamp()])
      return .ok
    }
  }

  func addTaskReward(
    _ db: Database, childId: String, amount: Int, issuerId: String, verifiedBy: String,
    title: String
  ) throws -> String {
    let group = newId()
    try insert(
      db, group, childId, .savings, "income_task", amount, sourceId: issuerId, note: title,
      recordedBy: verifiedBy)
    return group
  }

  func payoutForGoal(
    _ db: Database, childId: String, amount: Int, recordedBy: String, note: String?, goalId: String
  ) throws -> String {
    let group = newId()
    try movePayout(db, group, childId, amount, goalId: goalId, note: note, recordedBy: recordedBy)
    return group
  }

  private func movePayout(
    _ db: Database, _ group: String, _ childId: String, _ amount: Int, goalId: String?,
    note: String?, recordedBy: String
  ) throws {
    for (account, signed) in [(Account.savings, -amount), (.wallet, amount)] {
      try insert(
        db, group, childId, account, "payout", signed, goalId: goalId, note: note,
        recordedBy: recordedBy)
    }
  }

  private func insert(
    _ db: Database, _ group: String, _ childId: String, _ account: Account, _ kind: String,
    _ amount: Int, sourceId: String? = nil, goalId: String? = nil, note: String? = nil,
    message: String? = nil, recordedBy: String
  ) throws {
    try db.execute(
      sql: """
        INSERT INTO ledger_entry(id, group_id, child_id, account, kind, amount, occurred_on,
          source_id, goal_id, note, message, recorded_by, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """,
      arguments: [
        newId(), group, childId, account.rawValue, kind, amount, clock.today().description,
        sourceId, goalId, note.flatMap { $0.isBlank ? nil : $0 },
        message.flatMap { $0.isBlank ? nil : $0 }, recordedBy, clock.timestamp(),
      ])
  }
}
