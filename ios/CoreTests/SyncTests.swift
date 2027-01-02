import Foundation
import GRDB
import Testing

private struct MergeCases: Decodable {
  let family: [String]
  let cases: [Case]

  struct Case: Decodable, CustomTestStringConvertible {
    let name: String
    let mine: [String]
    let theirs: [String]
    let expect: [Expected]
    var testDescription: String { name }
  }

  struct Expected: Decodable {
    let sql: String
    let rows: [[Cell]]
  }

  enum Cell: Decodable, Equatable {
    case number(Double)
    case text(String)
    case null

    init(from decoder: any Decoder) throws {
      let value = try decoder.singleValueContainer()
      if value.decodeNil() {
        self = .null
      } else if let number = try? value.decode(Double.self) {
        self = .number(number)
      } else {
        self = .text(try value.decode(String.self))
      }
    }

    init(_ value: DatabaseValue) {
      switch value.storage {
      case .int64(let number): self = .number(Double(number))
      case .double(let number): self = .number(number)
      case .string(let text): self = .text(text)
      default: self = .null
      }
    }
  }

  static let file = try! JSONDecoder().decode(
    MergeCases.self, from: Data(contentsOf: shared("test-cases/merge.json")))
}

extension AppDatabase {
  fileprivate var everything: [String: [String]] {
    read { db in
      let tables = try! String.fetchAll(
        db, sql: "SELECT name FROM sqlite_master WHERE type = 'table'")
      return Dictionary(
        uniqueKeysWithValues: tables.map { table in
          (
            table,
            try! Row.fetchAll(db, sql: "SELECT * FROM \(table) ORDER BY 1").map(\.description)
          )
        })
    }
  }
}

struct MergeTests {
  private let folder = FileManager.default.temporaryDirectory

  private func phone(_ steps: [String]) throws -> AppDatabase {
    let phone = try AppDatabase(
      path: folder.appending(path: "\(newId()).db").path, migrations: migrations)
    for sql in MergeCases.file.family + steps {
      try phone.queue.write { try $0.execute(sql: sql) }
    }
    return phone
  }

  private func merge(_ other: AppDatabase, into phone: AppDatabase) throws {
    let copy = folder.appending(path: "\(newId()).db").path
    try other.queue.vacuum(into: copy)
    try phone.merge(copy, script: mergeScript)
  }

  @Test(arguments: MergeCases.file.cases)
  private func bothPhonesEndUpTheSame(_ test: MergeCases.Case) throws {
    let mine = try phone(test.mine)
    let theirs = try phone(test.theirs)
    let before = try phone(test.mine)
    try merge(theirs, into: mine)
    try merge(before, into: theirs)
    let merged = mine.everything
    #expect(merged == theirs.everything)
    try merge(theirs, into: mine)
    #expect(mine.everything == merged, "a second merge changes nothing")
    for expected in test.expect {
      let rows = try mine.queue.read { try Row.fetchAll($0, sql: expected.sql) }
      #expect(
        rows.map { $0.databaseValues.map(MergeCases.Cell.init) } == expected.rows, "\(expected.sql)"
      )
    }
  }

  @Test func everyTableIsMerged() throws {
    for table in try AppDatabase(path: nil, migrations: migrations).everything.keys {
      #expect(mergeScript.contains("FROM other.\(table) WHERE"), "\(table)")
    }
  }
}

/// Two phones of one family: the second starts from a backup of the first.
struct TwoPhonesTests {
  private final class Phone {
    let manager: BackupManager
    let today = MovableDay("2026-11-02")

    init() throws {
      manager = try BackupManager(
        directory: FileManager.default.temporaryDirectory.appending(path: newId()),
        migrations: migrations, merge: mergeScript, appVersion: "1.0.0")
    }

    var db: AppDatabase { manager.database }
    var members: MemberRepository { MemberRepository(db: db, clock: today.clock) }
    var ledger: LedgerRepository { LedgerRepository(db: db, clock: today.clock) }
    var goals: GoalRepository { GoalRepository(db: db, ledger: ledger, clock: today.clock) }
    var tasks: TaskRepository { TaskRepository(db: db, ledger: ledger, clock: today.clock) }
    var allowance: AllowanceRepository { AllowanceRepository(db: db, clock: today.clock) }
  }

  private let mine: Phone
  private let theirs: Phone
  private let mom: String
  private let ann: String

  init() throws {
    mine = try Phone()
    theirs = try Phone()
    mom = mine.members.createParent(name: "媽媽", pin: "1234").id
    ann = mine.members.createChild(name: "小安", birthday: day("2017-03-12"))
    #expect(
      mine.allowance.create(
        childId: ann,
        ScheduleInput(
          sourceId: mom, amount: 100, period: .weekly, weekday: 1, startDate: day("2026-11-09"))))
    _ = mine.tasks.create(
      title: "洗碗", reward: 50, issuerId: mom, childIds: [ann], createdBy: mom)
    _ = mine.tasks.propose(childId: ann, title: "洗車")
    _ = mine.ledger.addIncome(childId: ann, amount: 1000, sourceId: mom, recordedBy: mom)
    try theirs.manager.restore(mine.manager.snapshot(), password: nil)
  }

  private func sync() throws {
    let (a, b) = (try mine.manager.snapshot(), try theirs.manager.snapshot())
    try mine.manager.merge(b, password: nil)
    try theirs.manager.merge(a, password: nil)
    #expect(mine.db.everything == theirs.db.everything)
  }

  @Test func theSameThingDoneOnBothCountsOnce() throws {
    for phone in [mine, theirs] {
      phone.today.move(to: "2026-11-10")
      #expect(phone.allowance.backfillAll() == 1)
      let task = try #require(phone.tasks.pending(childId: ann).first)
      #expect(phone.tasks.complete(task.id, verifiedBy: mom) == .ok)
      let proposal = try #require(phone.tasks.proposals(childId: ann).first)
      #expect(phone.tasks.price(proposal.id, reward: 80, issuerId: mom) == .ok)
      let gift = try #require(phone.ledger.entries(ann).first { $0.kind == "income_onetime" })
      #expect(phone.ledger.voidGroup(gift.groupId, voidedBy: mom) == .ok)
    }
    try sync()
    #expect(mine.ledger.balances(ann).savings == 150)
    #expect(mine.tasks.completed(childId: ann).count == 1)
    #expect(mine.tasks.pending(childId: ann).map(\.title) == ["洗車"])
  }

  @Test func bothPhonesFillGoalsInTheSameOrder() throws {
    mine.today.move(to: "2026-11-03")
    _ = mine.goals.create(childId: ann, name: "樂高", target: 800, createdBy: ann)
    _ = theirs.goals.create(childId: ann, name: "腳踏車", target: 900, createdBy: ann)
    try sync()
    for phone in [mine, theirs] {
      #expect(phone.goals.views(ann).map(\.goal.name) == ["腳踏車", "樂高"])
      #expect(phone.goals.views(ann).map(\.saved) == [900, 100])
    }
  }

  @Test func aPayoutOnEachPhoneCanBeVoidedAfterwards() throws {
    _ = mine.ledger.payout(childId: ann, amount: 1000, recordedBy: mom)
    _ = theirs.ledger.payout(childId: ann, amount: 900, recordedBy: mom)
    _ = theirs.ledger.payout(childId: ann, amount: 100, recordedBy: mom)
    try sync()
    #expect(mine.ledger.balances(ann).savings == -1000)
    let small = try #require(mine.ledger.entries(ann).first { $0.amount == -100 })
    #expect(mine.ledger.voidGroup(small.groupId, voidedBy: mom) == .ok)
    #expect(mine.ledger.balances(ann).savings == -900)
  }

  @Test func anotherFamilyIsRefused() throws {
    let stranger = try Phone()
    _ = stranger.members.createParent(name: "別人", pin: "1234")
    let before = mine.db.everything
    #expect(throws: BackupError.otherFamily) {
      try mine.manager.merge(stranger.manager.snapshot(), password: nil)
    }
    #expect(mine.db.everything == before)
  }

  @Test func anOlderVersionIsUpgradedFirst() throws {
    let phone = try Phone()
    let old = try Data(contentsOf: shared("test-cases/android-v3.cacao"))
    try phone.manager.restore(old, password: nil)
    let before = phone.db.everything
    try phone.manager.merge(old, password: nil)
    #expect(phone.db.everything == before)
  }
}
