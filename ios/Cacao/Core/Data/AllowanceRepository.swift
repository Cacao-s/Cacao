import Foundation
import GRDB

struct ScheduleInput {
  var sourceId: String
  var amount: Int
  var period: Period
  var weekday: Int?
  var monthDay: Int?
  var startDate: LocalDate?
}

struct AllowanceRepository {
  let db: AppDatabase
  var clock = AppClock()

  func schedules(_ childId: String) -> [AllowanceSchedule] {
    db.read {
      try AllowanceSchedule.fetchAll(
        $0,
        sql: """
          SELECT * FROM allowance_schedule WHERE child_id = ? AND deleted_at IS NULL
          ORDER BY created_at
          """, arguments: [childId])
    }
  }

  func create(childId: String, _ input: ScheduleInput) -> Bool {
    let start = input.startDate ?? clock.today()
    guard valid(input), validStart(start) else { return false }
    let id = newId()
    let time = clock.timestamp()
    db.write { db in
      try db.execute(
        sql: """
          INSERT INTO allowance_schedule(id, child_id, source_id, amount, period, weekday,
            month_day, active_from, paused, created_at, updated_at)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?)
          """,
        arguments: [
          id, childId, input.sourceId, input.amount, input.period.rawValue, input.weekday,
          input.monthDay, start.description, time, time,
        ])
      _ = try backfill(db, id)
    }
    return true
  }

  func update(_ scheduleId: String, _ input: ScheduleInput) -> Bool {
    guard valid(input) else { return false }
    db.write { db in
      _ = try backfill(db, scheduleId)
      try db.execute(
        sql: """
          UPDATE allowance_schedule SET source_id = ?, amount = ?, period = ?, weekday = ?,
            month_day = ?, active_from = ?, updated_at = ? WHERE id = ?
          """,
        arguments: [
          input.sourceId, input.amount, input.period.rawValue, input.weekday, input.monthDay,
          max(clock.today(), try lastDue(db, scheduleId)?.adding(days: 1) ?? clock.today())
            .description, clock.timestamp(), scheduleId,
        ])
    }
    return true
  }

  func setPaused(_ scheduleId: String, _ paused: Bool) {
    db.write { db in
      if paused { _ = try backfill(db, scheduleId) }
      try db.execute(
        sql: """
          UPDATE allowance_schedule SET paused = ?,
            active_from = CASE WHEN ? THEN active_from ELSE ? END, updated_at = ? WHERE id = ?
          """,
        arguments: [paused, paused, clock.today().description, clock.timestamp(), scheduleId])
      if !paused { _ = try backfill(db, scheduleId) }
    }
  }

  func delete(_ scheduleId: String) {
    db.write { db in
      _ = try backfill(db, scheduleId)
      let time = clock.timestamp()
      try db.execute(
        sql: "UPDATE allowance_schedule SET deleted_at = ?, updated_at = ? WHERE id = ?",
        arguments: [time, time, scheduleId])
    }
  }

  @discardableResult
  func backfillAll() -> Int {
    db.write { db in
      try String.fetchAll(
        db, sql: "SELECT id FROM allowance_schedule WHERE deleted_at IS NULL AND paused = 0"
      ).reduce(0) { $0 + (try backfill(db, $1)) }
    }
  }

  func validStart(_ start: LocalDate) -> Bool {
    let today = clock.today()
    return start >= today.adding(years: -1) && start <= today.adding(years: 1)
  }

  private func backfill(_ db: Database, _ scheduleId: String) throws -> Int {
    guard
      let schedule = try AllowanceSchedule.fetchOne(
        db, sql: "SELECT * FROM allowance_schedule WHERE id = ?", arguments: [scheduleId]),
      !schedule.paused, schedule.deletedAt == nil,
      let activeFrom = LocalDate(schedule.activeFrom)
    else { return 0 }
    let dates = AllowanceDates.due(
      period: schedule.period, weekday: schedule.weekday, monthDay: schedule.monthDay,
      activeFrom: activeFrom,
      from: try lastDue(db, scheduleId)?.adding(days: 1) ?? activeFrom, to: clock.today())
    for due in dates {
      let id = "\(scheduleId):\(due)"
      try db.execute(
        sql: """
          INSERT OR IGNORE INTO ledger_entry(id, group_id, child_id, account, kind, amount,
            occurred_on, source_id, allowance_id, allowance_due, created_at)
          VALUES (?, ?, ?, 'savings', 'income_allowance', ?, ?, ?, ?, ?, ?)
          """,
        arguments: [
          id, id, schedule.childId, schedule.amount, due.description, schedule.sourceId,
          schedule.id, due.description, clock.timestamp(),
        ])
    }
    return dates.count
  }

  private func lastDue(_ db: Database, _ scheduleId: String) throws -> LocalDate? {
    try String.fetchOne(
      db, sql: "SELECT MAX(allowance_due) FROM ledger_entry WHERE allowance_id = ?",
      arguments: [scheduleId]
    ).flatMap { LocalDate($0) }
  }

  private func valid(_ input: ScheduleInput) -> Bool {
    guard input.amount > 0 else { return false }
    switch input.period {
    case .daily: return true
    case .weekly, .biweekly: return input.weekday.map((1...7).contains) ?? false
    case .monthly: return input.monthDay.map((1...31).contains) ?? false
    }
  }
}
