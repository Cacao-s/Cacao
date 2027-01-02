import Foundation
import os

let repository = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
  .deletingLastPathComponent()

func shared(_ path: String) -> URL { repository.appending(path: "shared/\(path)") }

let migrations: [String] = AppDatabase.migrationNames.map {
  try! String(contentsOf: shared("db/\($0).sql"), encoding: .utf8)
}

let mergeScript = try! String(contentsOf: shared("sync/merge.sql"), encoding: .utf8)

func day(_ text: String) -> LocalDate { LocalDate(text)! }

final class MovableDay: Sendable {
  private let current: OSAllocatedUnfairLock<LocalDate>

  init(_ text: String) { current = OSAllocatedUnfairLock(initialState: day(text)) }

  func move(to text: String) { current.withLock { $0 = day(text) } }

  var clock: AppClock {
    AppClock(
      now: { [self] in
        try! Date("\(current.withLock { $0 })T09:00:00Z", strategy: .iso8601)
      }, timeZone: .gmt)
  }
}

struct Family {
  let db: AppDatabase
  let members: MemberRepository
  let ledger: LedgerRepository
  let goals: GoalRepository
  let tasks: TaskRepository
  let allowance: AllowanceRepository
  let mom: String
  let grandpa: String
  let ann: String
  let ben: String

  init(clock: AppClock = AppClock()) throws {
    db = try AppDatabase(path: nil, migrations: migrations)
    members = MemberRepository(db: db, clock: clock)
    ledger = LedgerRepository(db: db, clock: clock)
    goals = GoalRepository(db: db, ledger: ledger, clock: clock)
    tasks = TaskRepository(db: db, ledger: ledger, clock: clock)
    allowance = AllowanceRepository(db: db, clock: clock)
    mom = members.createParent(name: "媽媽", pin: "1234").id
    grandpa = members.createElder(name: "爺爺", parentId: mom)
    ann = members.createChild(name: "小安", birthday: day("2017-03-12"))
    ben = members.createChild(name: "小明", birthday: day("2021-08-05"))
  }

  @discardableResult
  func income(_ amount: Int, goal: String? = nil) -> LedgerResult {
    ledger.addIncome(childId: ann, amount: amount, sourceId: mom, recordedBy: mom, goalId: goal)
  }

  func goal(_ name: String) -> GoalView { goals.views(ann).first { $0.goal.name == name }! }

  func addGoal(_ name: String, _ target: Int) -> String {
    _ = goals.create(childId: ann, name: name, target: target, createdBy: ann)
    return goal(name).id
  }
}
