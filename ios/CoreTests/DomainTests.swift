import Foundation
import Testing

struct SharedBalanceCases {
  struct File: Decodable { let cases: [Case] }
  struct Case: Decodable, CustomTestStringConvertible {
    let name: String
    let entries: [Entry]
    let voided: [String]
    let goals: [GoalCase]
    let expected: Expected
    var testDescription: String { name }
  }
  struct Entry: Decodable {
    let group: String
    let account: Account
    let kind: String
    let amount: Int
    let goal: String?
  }
  struct GoalCase: Decodable {
    let id: String
    let target: Int
    let priority: Double
    let fillEnabled: Bool
    let status: GoalStatus
    let locked: Int?
    let deleted: Bool?
  }
  struct Expected: Decodable {
    struct Progress: Decodable {
      let designated: Int
      let filled: Int
      let achievable: Bool
    }
    let savings: Int
    let wallet: Int
    let locked: Int
    let available: Int
    let goals: [String: Progress]
  }

  static let cases = try! JSONDecoder().decode(
    File.self, from: Data(contentsOf: shared("test-cases/balances.json"))
  ).cases

  @Test(arguments: cases)
  func matchesAndroid(_ item: Case) {
    let result = BalanceCalculator.calculate(
      lines: item.entries.map {
        LedgerLine(
          groupId: $0.group, account: $0.account, kind: $0.kind, amount: $0.amount, goalId: $0.goal)
      },
      voidedGroups: Set(item.voided),
      goals: item.goals.map {
        GoalState(
          id: $0.id, target: $0.target, priority: $0.priority, fillEnabled: $0.fillEnabled,
          status: $0.status, lockedAmount: $0.locked ?? 0, deleted: $0.deleted ?? false)
      })
    #expect(
      result
        == Balances(
          savings: item.expected.savings, wallet: item.expected.wallet,
          locked: item.expected.locked, available: item.expected.available,
          goals: item.expected.goals.mapValues {
            GoalProgress(
              designated: $0.designated, filled: $0.filled, achievable: $0.achievable)
          }))
  }
}

struct AllowanceDatesTests {
  private func due(
    _ period: Period, weekday: Int? = nil, monthDay: Int? = nil, activeFrom: String, from: String,
    to: String
  ) -> [String] {
    AllowanceDates.due(
      period: period, weekday: weekday, monthDay: monthDay, activeFrom: day(activeFrom),
      from: day(from), to: day(to)
    ).map(\.description)
  }

  @Test func daily() {
    #expect(
      due(.daily, activeFrom: "2026-11-01", from: "2026-10-01", to: "2026-11-03")
        == ["2026-11-01", "2026-11-02", "2026-11-03"])
  }

  @Test func weeklyOnMonday() {
    #expect(
      due(.weekly, weekday: 1, activeFrom: "2026-11-01", from: "2026-11-01", to: "2026-11-20")
        == ["2026-11-02", "2026-11-09", "2026-11-16"])
  }

  @Test func biweeklyKeepsItsRhythmWhenResumedLater() {
    #expect(
      due(.biweekly, weekday: 5, activeFrom: "2026-11-01", from: "2026-11-01", to: "2026-12-31")
        == ["2026-11-06", "2026-11-20", "2026-12-04", "2026-12-18"])
    #expect(
      due(.biweekly, weekday: 5, activeFrom: "2026-11-01", from: "2026-11-21", to: "2026-12-31")
        == ["2026-12-04", "2026-12-18"])
  }

  @Test func monthlyOn31PaysOnTheLastDayOfShortMonths() {
    #expect(
      due(.monthly, monthDay: 31, activeFrom: "2026-11-01", from: "2026-11-01", to: "2027-03-01")
        == ["2026-11-30", "2026-12-31", "2027-01-31", "2027-02-28"])
  }

  @Test func nothingOutsideTheActiveRange() {
    #expect(due(.daily, activeFrom: "2026-12-01", from: "2026-11-01", to: "2026-11-30").isEmpty)
    #expect(
      due(.monthly, monthDay: 15, activeFrom: "2026-11-16", from: "2026-11-16", to: "2026-12-14")
        .isEmpty)
  }
}

struct DateTests {
  @Test(arguments: ["20230830", "2023-08-30", "2023/8/30", " 2023.08.30 "])
  func acceptsCommonFormats(_ input: String) {
    #expect(DateInput.parse(input) == day("2023-08-30"))
  }

  @Test(arguments: ["2023-02-29", "20231301", "2023830", "", "23-08-30", "２０２３０８３０"])
  func rejectsImpossibleDates(_ input: String) {
    #expect(DateInput.parse(input) == nil)
  }

  @Test func birthdayCannotBeInTheFuture() {
    let today = day("2026-11-02")
    #expect(DateInput.parseBirthday("20261102", today: today) == today)
    #expect(DateInput.parseBirthday("20261103", today: today) == nil)
  }

  @Test func ageTurnsOverOnTheBirthday() {
    let birthday = day("2017-03-12")
    #expect(birthday.fullYears(until: day("2026-03-11")) == 8)
    #expect(birthday.fullYears(until: day("2026-03-12")) == 9)
    #expect(ageYear(birthday: birthday, age: 9) == (day("2026-03-12"), day("2027-03-12")))
    #expect(day("2020-02-29").adding(years: 1) == day("2021-02-28"))
  }

  @Test func timestampsAlwaysCarryMilliseconds() {
    #expect(MovableDay("2026-11-02").clock.timestamp() == "2026-11-02T09:00:00.000Z")
  }

  @Test func moneyFormat() {
    #expect(money(1_234_567) == "$1,234,567")
  }
}
