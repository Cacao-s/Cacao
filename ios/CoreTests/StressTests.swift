import Foundation
import Testing

private let family = ProcessInfo.processInfo.environment["STRESS_DB"]

/// The data layer with the family of docs/scripts/stress-db.py. Skipped unless docs/scripts/stress-core.sh runs it.
@Suite(.serialized, .enabled(if: family != nil))
struct StressTests {
  private func perf<T>(_ name: String, times: Int = 5, _ work: () throws -> T) rethrows -> T {
    var took: [Duration] = []
    var result: T?
    for _ in 0..<times {
      result = nil
      took.append(try ContinuousClock().measure { result = try work() })
    }
    let ms = took.sorted()[times / 2] / .milliseconds(1)
    print(#"PERF {"name":"\#(name)","ms":\#(String(format: "%.2f", ms))}"#)
    return result!
  }

  @Test func repositories() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: newId())
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try FileManager.default.copyItem(
      at: URL(filePath: family!), to: folder.appending(path: "cacao.db"))
    let backups = try BackupManager(
      directory: folder, migrations: migrations, merge: mergeScript, appVersion: "stress")
    let db = backups.database
    let members = MemberRepository(db: db)
    let ledger = LedgerRepository(db: db)
    let goals = GoalRepository(db: db, ledger: ledger)
    let tasks = TaskRepository(db: db, ledger: ledger)
    let allowance = AllowanceRepository(db: db)
    let mom = members.members().first { $0.name == "Mom" }!.id
    let ann = members.members().first { $0.name == "Ann" }!.id
    let ben = members.members().first { $0.name == "Ben" }!.id

    _ = perf("PIN: right") { members.verifyPin(mom, "1234") }
    _ = perf("PIN: wrong, both parents") { members.parent(forPin: "0000") }
    let balances = perf("balances") { ledger.balances(ann) }
    #expect(balances.goals.count == 20)
    #expect(perf("entries") { ledger.entries(ann) }.count > 1000)
    _ = perf("savings entries") { ledger.entries(ann, .savings) }
    #expect(perf("latest gift") { ledger.latestGift(ann) } != nil)
    _ = perf("goals") { goals.views(ann) }
    #expect(perf("completed tasks") { tasks.completed(childId: ann) }.count > 300)
    _ = perf("pending tasks") { tasks.pending() }
    let year = (from: AppClock().today().adding(years: -1), to: AppClock().today())
    _ = perf("growth") { ledger.growth(ann, from: year.from, to: year.to) }
    _ = perf("nothing to add when opened") { allowance.backfillAll() }
    #expect(perf("payout") { ledger.payout(childId: ann, amount: 1, recordedBy: mom) } == .ok)
    _ = perf("expense") {
      ledger.addWalletExpense(childId: ann, amount: 1, recordedBy: ann, note: "x")
    }
    _ = perf("allowance from a year ago", times: 1) {
      allowance.create(
        childId: ben,
        ScheduleInput(sourceId: mom, amount: 1, period: .daily, startDate: year.from))
    }
    let backup = try perf("export", times: 3) { try backups.snapshot() }
    let locked = try perf("export with a password", times: 3) {
      try backups.snapshot(password: "secret")
    }
    try perf("import", times: 1) { try backups.restore(backup, password: nil) }
    try perf("import with a password", times: 1) {
      try backups.restore(locked, password: "secret")
    }
  }
}
