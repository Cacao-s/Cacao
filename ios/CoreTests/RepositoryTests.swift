import Foundation
import GRDB
import Testing

struct SchemaTests {
  private let now = "2026-11-02T00:00:00Z"

  private func version1() throws -> DatabaseQueue {
    let queue = try DatabaseQueue(
      path: FileManager.default.temporaryDirectory.appending(path: "\(newId()).db").path)
    try queue.write {
      try $0.execute(sql: migrations[0])
      try $0.execute(sql: "PRAGMA user_version = 1")
    }
    return queue
  }

  private func add(_ queue: DatabaseQueue, _ id: String, _ role: String) throws {
    try queue.write {
      try $0.execute(
        sql: """
          INSERT INTO member(id, role, name, avatar_color, pin_hash, created_at, updated_at)
          VALUES (?, ?, ?, 'mint', 'h', ?, ?)
          """, arguments: [id, role, id, now, now])
    }
  }

  private func upgrade(_ queue: DatabaseQueue) throws -> AppDatabase {
    let path = queue.path
    try queue.close()
    return try AppDatabase(path: path, migrations: migrations)
  }

  @Test func oneParentTakesTheExistingElders() throws {
    let old = try version1()
    try add(old, "p1", "parent")
    try add(old, "e1", "elder")
    #expect(MemberRepository(db: try upgrade(old)).elderSides() == ["e1": "p1"])
  }

  @Test func twoParentsLeaveEldersUnassigned() throws {
    let old = try version1()
    try add(old, "p1", "parent")
    try add(old, "p2", "parent")
    try add(old, "e1", "elder")
    #expect(MemberRepository(db: try upgrade(old)).elderSides().isEmpty)
  }

  @Test func oldRecordsGetTheIdsNewOnesUse() throws {
    let old = try version1()
    try add(old, "mom", "parent")
    try old.write {
      try $0.execute(
        sql: """
          INSERT INTO member(id, role, name, birthday, avatar_color, created_at, updated_at)
            VALUES ('ann', 'child', 'ann', '2017-03-12', 'mint', '', '');
          INSERT INTO allowance_schedule(id, child_id, source_id, amount, period, active_from,
            created_at, updated_at) VALUES ('s', 'ann', 'mom', 10, 'daily', '2026-11-01', '', '');
          INSERT INTO task(id, batch_id, child_id, title, reward_amount, issuer_id, created_by,
            created_at, updated_at)
            VALUES ('t1', 'b', 'ann', 't', 50, 'mom', 'mom', '', ''),
              ('t2', 'b', 'ann', 't', 50, 'mom', 'mom', '', '');
          INSERT INTO ledger_entry(id, group_id, child_id, account, kind, amount, occurred_on,
            allowance_id, allowance_due, created_at)
            VALUES ('r1', 'r1', 'ann', 'savings', 'income_allowance', 10, '', 's', '2026-11-01', ''),
              ('r2', 'r2', 'ann', 'savings', 'income_allowance', 10, '', 's', '2026-11-02', ''),
              ('r3', 'g3', 'ann', 'savings', 'income_task', 50, '', NULL, NULL, ''),
              ('r4', 'g4', 'ann', 'savings', 'income_task', 50, '', NULL, NULL, ''),
              ('r5', 'g5', 'ann', 'savings', 'income_onetime', 7, '', NULL, NULL, '');
          INSERT INTO task_completion(id, task_id, verified_by, ledger_group_id, completed_at)
            VALUES ('c1', 't1', 'mom', 'g3', ''), ('c2', 't2', 'mom', 'g4', '');
          INSERT INTO ledger_void(id, group_id, voided_by, created_at)
            VALUES ('v1', 'r2', 'mom', ''), ('v2', 'g4', 'mom', ''), ('v3', 'g5', 'mom', '');
          """)
    }
    let db = try upgrade(old)
    func ids(_ sql: String) -> [String] { db.read { try! String.fetchAll($0, sql: sql) } }
    let fixed = ["s:2026-11-01", "s:2026-11-02", "t1", "t2"]
    #expect(ids("SELECT id FROM ledger_entry ORDER BY created_at, id") == ["r5"] + fixed)
    #expect(ids("SELECT group_id FROM ledger_entry ORDER BY group_id") == ["g5"] + fixed)
    #expect(ids("SELECT id || ledger_group_id FROM task_completion") == ["t1t1", "t2t2"])
    #expect(ids("SELECT id FROM ledger_void ORDER BY id") == ["g5", "s:2026-11-02", "t2"])
    #expect(LedgerRepository(db: db).balances("ann").savings == 60, "the same records are void")
  }

  @Test func versionMatchesTheSharedSQL() throws {
    let files = try FileManager.default.contentsOfDirectory(atPath: shared("db").path)
    #expect(files.filter { $0.hasSuffix(".sql") }.count == AppDatabase.schemaVersion)
    let db = try AppDatabase(path: nil, migrations: migrations)
    #expect(db.read { try! Int.fetchOne($0, sql: "PRAGMA user_version") } == 4)
  }
}

struct MemberTests {
  let family: Family
  init() throws { family = try Family() }

  @Test func recoveryCodeResetsPinOnce() throws {
    let members = family.members
    let dad = members.createParent(name: "爸爸", pin: "4321")
    #expect(dad.recoveryCode.count == 19)
    #expect(members.resetPin(dad.id, recoveryInput: "WRONG-CODE", newPin: "5678") == nil)
    let next = try #require(
      members.resetPin(dad.id, recoveryInput: dad.recoveryCode.lowercased(), newPin: "5678"))
    #expect(members.verifyPin(dad.id, "5678"))
    #expect(!members.verifyPin(dad.id, "4321"))
    #expect(members.resetPin(dad.id, recoveryInput: dad.recoveryCode, newPin: "9999") == nil)
    #expect(members.resetPin(dad.id, recoveryInput: next, newPin: "9999") != nil)
  }

  @Test func onlyTheOtherParentCanReset() {
    let members = family.members
    let dad = members.createParent(name: "爸爸", pin: "4321").id
    #expect(
      members.resetPin(family.mom, helperId: dad, helperPin: "0000", newPin: "5678") == nil)
    #expect(
      members.resetPin(family.mom, helperId: family.mom, helperPin: "1234", newPin: "5678") == nil)
    #expect(
      members.resetPin(family.mom, helperId: dad, helperPin: "4321", newPin: "5678") != nil)
    #expect(members.verifyPin(family.mom, "5678"))
  }

  @Test func anyParentPinUnlocksParentMode() {
    _ = family.members.createParent(name: "爸爸", pin: "4321")
    #expect(family.members.parent(forPin: "4321")?.name == "爸爸")
    #expect(family.members.parent(forPin: "0000") == nil)
  }

  @Test func elderSideCanMove() {
    let dad = family.members.createParent(name: "爸爸", pin: "4321").id
    #expect(family.members.elderSides() == [family.grandpa: family.mom])
    family.members.setElderSide(elderId: family.grandpa, parentId: dad)
    #expect(family.members.elderSides() == [family.grandpa: dad])
  }

  @Test func childPasswordIsOptional() {
    let members = family.members
    #expect(members.verifyChildPassword(family.ann, ""))
    members.setChildPassword(family.ann, "2468")
    #expect(members.verifyChildPassword(family.ann, "2468"))
    #expect(!members.verifyChildPassword(family.ann, "1111"))
    members.setChildPassword(family.ann, nil)
    #expect(members.verifyChildPassword(family.ann, ""))
  }

  @Test func blankNamesAreRejected() {
    #expect(!family.members.rename(family.ann, to: "  "))
    #expect(family.members.rename(family.ann, to: " 小安安 "))
    #expect(family.members.member(family.ann)?.name == "小安安")
  }
}

struct LedgerTests {
  let family: Family
  init() throws { family = try Family() }

  @Test func incomeAndPayout() {
    let ledger = family.ledger
    #expect(
      ledger.addIncome(
        childId: family.ann, amount: 500, sourceId: family.grandpa, recordedBy: family.mom,
        note: "紅包", message: "新年快樂") == .ok)
    #expect(ledger.payout(childId: family.ann, amount: 300, recordedBy: family.mom) == .ok)
    let balances = ledger.balances(family.ann)
    #expect(balances.savings == 200)
    #expect(balances.wallet == 300)
    #expect(balances.available == 200)
    #expect(ledger.entries(family.ann).count == 3)
  }

  @Test func payoutCannotExceedAvailable() {
    family.income(500)
    #expect(
      family.ledger.payout(childId: family.ann, amount: 501, recordedBy: family.mom)
        == .overAvailable(500))
    #expect(
      family.ledger.payout(childId: family.ann, amount: 0, recordedBy: family.mom)
        == .invalidAmount)
    #expect(family.ledger.balances(family.ann).savings == 500)
  }

  @Test func cashStaysWithTheChildAsOneGroup() {
    _ = family.ledger.addIncome(
      childId: family.ann, amount: 1000, sourceId: family.grandpa, recordedBy: family.mom,
      cashToWallet: true)
    #expect(family.ledger.balances(family.ann).savings == 0)
    #expect(family.ledger.balances(family.ann).wallet == 1000)
    #expect(Set(family.ledger.entries(family.ann).map(\.groupId)).count == 1)
  }

  @Test func voidingAPayoutUndoesBothSides() throws {
    family.income(500)
    _ = family.ledger.payout(childId: family.ann, amount: 300, recordedBy: family.mom)
    let payout = try #require(family.ledger.entries(family.ann).first { $0.kind == "payout" })
    #expect(family.ledger.voidGroup(payout.groupId, voidedBy: family.mom) == .ok)
    #expect(family.ledger.balances(family.ann).savings == 500)
    #expect(family.ledger.balances(family.ann).wallet == 0)
    #expect(family.ledger.entries(family.ann).filter(\.voided).count == 2)
  }

  @Test func theGiftCardSkipsVoidedIncomeAndIncomeFromNobody() throws {
    let ledger = family.ledger
    #expect(ledger.latestGift(family.ann) == nil)
    family.income(500)
    family.income(200)
    let mistake = try #require(ledger.entries(family.ann).first { $0.amount == 200 })
    _ = ledger.voidGroup(mistake.groupId, voidedBy: family.mom)
    _ = ledger.payout(childId: family.ann, amount: 100, recordedBy: family.mom)
    #expect(ledger.latestGift(family.ann)?.amount == 500)
  }

  @Test func eachBookShowsItsOwnRecords() {
    family.income(500)
    _ = family.ledger.payout(childId: family.ann, amount: 300, recordedBy: family.mom)
    #expect(family.ledger.entries(family.ann, .savings).map(\.amount) == [-300, 500])
    #expect(family.ledger.entries(family.ann, .wallet).map(\.amount) == [300])
  }

  @Test func voidingCannotMakeSavingsNegative() throws {
    family.income(500)
    let income = try #require(family.ledger.entries(family.ann).first)
    _ = family.ledger.payout(childId: family.ann, amount: 300, recordedBy: family.mom)
    #expect(
      family.ledger.voidGroup(income.groupId, voidedBy: family.mom) == .wouldGoNegative)
    #expect(family.ledger.balances(family.ann).savings == 200)
  }

  @Test func expenseAndCalibration() {
    let ledger = family.ledger
    family.income(500)
    _ = ledger.payout(childId: family.ann, amount: 300, recordedBy: family.mom)
    _ = ledger.addWalletExpense(
      childId: family.ann, amount: 80, recordedBy: family.ann, note: "文具")
    #expect(ledger.balances(family.ann).wallet == 220)
    _ = ledger.calibrateWallet(childId: family.ann, actual: 120, recordedBy: family.ann)
    #expect(ledger.balances(family.ann).wallet == 120)
    #expect(ledger.entries(family.ann).first { $0.kind == "wallet_adjustment" }?.amount == -100)
    _ = ledger.calibrateWallet(childId: family.ann, actual: 0, recordedBy: family.ann)
    _ = ledger.calibrateWallet(childId: family.ann, actual: 0, recordedBy: family.ann)
    #expect(ledger.balances(family.ann).wallet == 0)
    #expect(
      ledger.entries(family.ann).filter { $0.kind == "wallet_adjustment" }.count == 2,
      "no entry when nothing changed")
  }

  @Test func growthCountsTheAgeYear() throws {
    let today = day("2026-11-02")
    let family = try Family(clock: MovableDay("2026-11-02").clock)
    family.income(500)
    family.income(200)
    let mistake = try #require(family.ledger.entries(family.ann).first { $0.amount == 200 })
    _ = family.ledger.voidGroup(mistake.groupId, voidedBy: family.mom)
    _ = family.tasks.create(
      title: "整理房間", reward: 50, issuerId: family.mom, childIds: [family.ann],
      createdBy: family.mom)
    _ = family.tasks.complete(
      try #require(family.tasks.pending(childId: family.ann).first).id, verifiedBy: family.mom)
    let lego = family.addGoal("樂高", 300)
    _ = family.goals.confirm(childId: family.ann, goalId: lego)
    _ = family.goals.payout(
      childId: family.ann, goalId: lego, amount: 300, parentId: family.mom)
    #expect(
      family.ledger.growth(family.ann, from: today, to: today.adding(days: 1))
        == Growth(saved: 550, tasksDone: 1, goalsDone: 1))
    #expect(
      family.ledger.growth(family.ann, from: today.adding(years: -1), to: today)
        == Growth(saved: 0, tasksDone: 0, goalsDone: 0))
  }
}

struct GoalTests {
  let family: Family
  init() throws { family = try Family() }

  @Test func waterfallFillsByPriority() {
    family.income(1000)
    let lego = family.addGoal("樂高", 600)
    let bike = family.addGoal("腳踏車", 3000)
    #expect(family.goal("樂高").achievable)
    #expect(family.goal("腳踏車").saved == 400)

    family.goals.reorder(childId: family.ann, goalIds: [bike, lego])
    #expect(family.goal("腳踏車").saved == 1000)
    #expect(!family.goal("樂高").achievable)

    family.goals.setFill(bike, false)
    #expect(family.goal("樂高").achievable)
  }

  @Test func confirmingLocksMoneyAndRevertingUnlocksIt() {
    family.income(1000)
    let lego = family.addGoal("樂高", 600)
    #expect(family.goals.confirm(childId: family.ann, goalId: lego) == .ok)
    #expect(family.ledger.balances(family.ann).locked == 600)
    #expect(
      family.ledger.payout(childId: family.ann, amount: 500, recordedBy: family.mom)
        == .overAvailable(400))
    #expect(
      family.goals.changeTarget(
        childId: family.ann, goalId: lego, target: 700, memberId: family.mom) == .notAllowed)
    #expect(
      family.goals.revert(childId: family.ann, goalId: lego, memberId: family.ann) == .ok)
    #expect(family.ledger.balances(family.ann).locked == 0)
    #expect(
      family.goals.changeTarget(
        childId: family.ann, goalId: lego, target: 700, memberId: family.mom) == .ok)
    #expect(family.goal("樂高").goal.targetAmount == 700)
  }

  @Test func cannotConfirmWithoutEnoughMoney() {
    family.income(100)
    let lego = family.addGoal("樂高", 600)
    #expect(family.goals.confirm(childId: family.ann, goalId: lego) == .notAllowed)
  }

  @Test func cheaperPriceReturnsTheRest() {
    family.income(3000)
    let bike = family.addGoal("腳踏車", 3000)
    _ = family.goals.confirm(childId: family.ann, goalId: bike)
    #expect(
      family.goals.payout(childId: family.ann, goalId: bike, amount: 3480, parentId: family.mom)
        == .overLocked(3000))
    #expect(
      family.goals.payout(childId: family.ann, goalId: bike, amount: 2800, parentId: family.mom)
        == .ok)
    let balances = family.ledger.balances(family.ann)
    #expect(balances.savings == 200)
    #expect(balances.available == 200)
    #expect(balances.wallet == 2800)
    #expect(family.goal("腳踏車").state.status == .completed)
  }

  @Test func voidingAGoalPayoutLocksItAgain() throws {
    family.income(3000)
    let bike = family.addGoal("腳踏車", 3000)
    _ = family.goals.confirm(childId: family.ann, goalId: bike)
    _ = family.goals.payout(
      childId: family.ann, goalId: bike, amount: 3000, parentId: family.mom)
    let payout = try #require(family.ledger.entries(family.ann).first { $0.goalId == bike })
    #expect(family.ledger.voidGroup(payout.groupId, voidedBy: family.mom) == .ok)
    #expect(family.goal("腳踏車").state.status == .achieved)
    #expect(family.ledger.balances(family.ann).locked == 3000)
  }

  @Test func designatedMoneyIsReservedUntilTheGoalIsDeleted() {
    family.income(500)
    let book = family.addGoal("繪本", 800)
    family.income(500, goal: book)
    #expect(family.goal("繪本").progress?.designated == 500)
    #expect(family.ledger.balances(family.ann).available == 500)
    family.goals.delete(book)
    #expect(family.ledger.balances(family.ann).available == 1000)
    #expect(family.goals.views(family.ann).isEmpty)
  }
}

struct TaskTests {
  let family: Family
  init() throws { family = try Family() }

  private func add(_ title: String, _ reward: Int, for children: [String], from issuer: String)
    -> TaskResult
  {
    family.tasks.create(
      title: title, reward: reward, issuerId: issuer, childIds: children, createdBy: family.mom)
  }

  @Test func eachChildGetsTheirOwnCopy() throws {
    #expect(add("讀一本書", 100, for: [family.ann, family.ben], from: family.grandpa) == .ok)
    #expect(family.tasks.pending().count == 2)
    let task = try #require(family.tasks.pending(childId: family.ann).first)
    #expect(family.tasks.complete(task.id, verifiedBy: family.mom) == .ok)
    #expect(family.ledger.balances(family.ann).savings == 100)
    #expect(family.ledger.balances(family.ben).savings == 0)
    let entry = try #require(family.ledger.entries(family.ann).first)
    #expect(entry.sourceId == family.grandpa)
    #expect(entry.kind == "income_task")
    #expect(entry.id == task.id, "the Android app uses the same id")
    #expect(entry.groupId == task.id)
    #expect(family.tasks.complete(task.id, verifiedBy: family.mom) == .alreadyDone)
    #expect(family.ledger.balances(family.ann).savings == 100)
  }

  @Test func editableOnlyBeforeApproval() throws {
    _ = add("整理房間", 50, for: [family.ann, family.ben], from: family.grandpa)
    let id = try #require(family.tasks.pending(childId: family.ann).first).id
    func edit(_ title: String, _ reward: Int) -> TaskResult {
      family.tasks.update(
        id, title: title, childId: family.ann, reward: reward, issuerId: family.mom)
    }
    #expect(edit("整理房間", 0) == .invalid)
    #expect(edit("  ", 80) == .invalid)
    #expect(edit("整理書桌", 80) == .ok)
    #expect(family.tasks.pending(childId: family.ben).first?.title == "整理房間")
    _ = family.tasks.complete(id, verifiedBy: family.mom)
    let entry = try #require(family.ledger.entries(family.ann).first)
    #expect(entry.note == "整理書桌")
    #expect(entry.amount == 80)
    #expect(entry.sourceId == family.mom)
    #expect(edit("改不了", 100) == .alreadyDone)
    #expect(family.tasks.delete(id) == .alreadyDone)
  }

  @Test func canMoveToAnotherChild() throws {
    _ = add("洗碗", 30, for: [family.ann], from: family.mom)
    let id = try #require(family.tasks.pending(childId: family.ann).first).id
    #expect(
      family.tasks.update(
        id, title: "洗碗", childId: family.ben, reward: 30, issuerId: family.mom) == .ok)
    #expect(family.tasks.pending(childId: family.ann).isEmpty)
    #expect(family.tasks.pending(childId: family.ben).map(\.id) == [id])
  }

  @Test func invalidAndDeleted() throws {
    #expect(add("", 50, for: [family.ann], from: family.mom) == .invalid)
    #expect(add("洗碗", 0, for: [family.ann], from: family.mom) == .invalid)
    #expect(add("洗碗", 30, for: [], from: family.mom) == .invalid)
    _ = add("洗碗", 30, for: [family.ann], from: family.mom)
    let id = try #require(family.tasks.pending().first).id
    #expect(family.tasks.delete(id) == .ok)
    #expect(family.tasks.pending().isEmpty)
    #expect(family.tasks.complete(id, verifiedBy: family.mom) == .invalid)
  }

  @Test func proposalBecomesATaskOncePriced() throws {
    #expect(family.tasks.propose(childId: family.ann, title: " ") == .invalid)
    #expect(family.tasks.propose(childId: family.ann, title: "洗碗") == .ok)
    let proposal = try #require(family.tasks.proposals(childId: family.ann).first)
    #expect(family.tasks.pending().isEmpty)
    #expect(family.tasks.price(proposal.id, reward: 0, issuerId: family.mom) == .invalid)
    #expect(family.tasks.price(proposal.id, reward: 30, issuerId: family.mom) == .ok)
    #expect(family.tasks.proposals().isEmpty)
    #expect(family.tasks.pending(childId: family.ann).first?.rewardAmount == 30)
    #expect(family.tasks.price(proposal.id, reward: 30, issuerId: family.mom) == .invalid)
    _ = family.tasks.propose(childId: family.ben, title: "澆花")
    family.tasks.deleteProposal(try #require(family.tasks.proposals().first).id)
    #expect(family.tasks.proposals().isEmpty)
  }
}

struct AllowanceTests {
  let today = MovableDay("2026-11-02")
  let family: Family
  init() throws { family = try Family(clock: today.clock) }

  private func create(
    _ amount: Int, _ period: Period, weekday: Int? = nil, monthDay: Int? = nil,
    start: String? = nil
  ) -> Bool {
    family.allowance.create(
      childId: family.ann,
      ScheduleInput(
        sourceId: family.mom, amount: amount, period: period, weekday: weekday,
        monthDay: monthDay, startDate: start.map(day)))
  }

  private var savings: Int { family.ledger.balances(family.ann).savings }
  private var dates: [String] { family.ledger.entries(family.ann).map(\.occurredOn) }

  @Test func missedDaysArePaidOnTheirOwnDates() throws {
    #expect(create(100, .weekly, weekday: 1))
    #expect(savings == 100)
    today.move(to: "2026-11-20")
    #expect(family.allowance.backfillAll() == 2)
    #expect(dates == ["2026-11-16", "2026-11-09", "2026-11-02"])
    let schedule = try #require(family.allowance.schedules(family.ann).first)
    let first = try #require(family.ledger.entries(family.ann).last)
    #expect(first.id == "\(schedule.id):2026-11-02", "the Android app uses the same id")
    #expect(first.groupId == first.id)
    #expect(family.allowance.backfillAll() == 0)
  }

  @Test func pausedDaysAreNotPaid() throws {
    #expect(create(10, .daily))
    let id = try #require(family.allowance.schedules(family.ann).first).id
    today.move(to: "2026-11-04")
    family.allowance.setPaused(id, true)
    #expect(savings == 30)
    today.move(to: "2026-11-10")
    #expect(family.allowance.backfillAll() == 0)
    family.allowance.setPaused(id, false)
    #expect(savings == 40)
  }

  @Test func newAmountStartsWithTheNextPayment() throws {
    #expect(create(10, .daily))
    let id = try #require(family.allowance.schedules(family.ann).first).id
    today.move(to: "2026-11-03")
    #expect(
      family.allowance.update(
        id, ScheduleInput(sourceId: family.mom, amount: 50, period: .daily)))
    #expect(savings == 20)
    today.move(to: "2026-11-05")
    family.allowance.backfillAll()
    #expect(savings == 120)
  }

  @Test func deletingPaysWhatIsDueFirst() throws {
    #expect(create(10, .daily))
    let id = try #require(family.allowance.schedules(family.ann).first).id
    today.move(to: "2026-11-04")
    family.allowance.delete(id)
    #expect(savings == 30)
    #expect(family.allowance.schedules(family.ann).isEmpty)
    today.move(to: "2026-11-06")
    #expect(family.allowance.backfillAll() == 0)
  }

  @Test func incompleteInputIsRejected() {
    #expect(!create(0, .daily))
    #expect(!create(100, .weekly))
    #expect(!create(100, .monthly, monthDay: 32))
  }

  @Test func startDateMayBeUpToAYearAway() {
    #expect(create(100, .weekly, weekday: 1, start: "2026-10-12"))
    #expect(dates == ["2026-11-02", "2026-10-26", "2026-10-19", "2026-10-12"])
    #expect(!create(100, .daily, start: "2025-11-01"))
    #expect(!create(100, .daily, start: "2027-11-03"))
  }

  @Test func futureStartPaysNothingUntilThen() {
    #expect(create(100, .weekly, weekday: 1, start: "2026-11-10"))
    #expect(savings == 0)
    today.move(to: "2026-11-16")
    family.allowance.backfillAll()
    #expect(savings == 100)
  }
}
