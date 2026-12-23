import Foundation

struct LocalDate: Hashable, Comparable, CustomStringConvertible, Sendable {
  let year: Int
  let month: Int
  let day: Int

  private static let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
  }()

  init?(year: Int, month: Int, day: Int) {
    guard (1...9999).contains(year), (1...12).contains(month), day >= 1,
      day <= Self.length(year: year, month: month)
    else { return nil }
    self.year = year
    self.month = month
    self.day = day
  }

  init?(_ iso: String) {
    guard let match = iso.wholeMatch(of: /(\d{4})-(\d{2})-(\d{2})/),
      let year = Int(match.1), let month = Int(match.2), let day = Int(match.3)
    else { return nil }
    self.init(year: year, month: month, day: day)
  }

  init(_ date: Date, in timeZone: TimeZone) {
    var calendar = Self.calendar
    calendar.timeZone = timeZone
    self.init(calendar.dateComponents([.year, .month, .day], from: date))
  }

  private init(_ parts: DateComponents) {
    year = parts.year!
    month = parts.month!
    day = parts.day!
  }

  var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

  /// Monday = 1 … Sunday = 7.
  var isoWeekday: Int { (Self.calendar.component(.weekday, from: date) + 5) % 7 + 1 }

  var lengthOfMonth: Int { Self.length(year: year, month: month) }

  func adding(days: Int) -> LocalDate { adding(.day, days) }
  func adding(months: Int) -> LocalDate { adding(.month, months) }
  func adding(years: Int) -> LocalDate { adding(.year, years) }

  func with(day: Int) -> LocalDate { LocalDate(year: year, month: month, day: day)! }

  func fullYears(until end: LocalDate) -> Int {
    end.year - year - ((end.month, end.day) < (month, day) ? 1 : 0)
  }

  static func < (a: LocalDate, b: LocalDate) -> Bool {
    (a.year, a.month, a.day) < (b.year, b.month, b.day)
  }

  private var date: Date {
    Self.calendar.date(from: DateComponents(year: year, month: month, day: day))!
  }

  private func adding(_ component: Calendar.Component, _ value: Int) -> LocalDate {
    let moved = Self.calendar.date(byAdding: component, value: value, to: date)!
    return LocalDate(Self.calendar.dateComponents([.year, .month, .day], from: moved))
  }

  private static func length(year: Int, month: Int) -> Int {
    switch month {
    case 2: year % 4 == 0 && (year % 100 != 0 || year % 400 == 0) ? 29 : 28
    case 4, 6, 9, 11: 30
    default: 31
    }
  }
}

struct AppClock: Sendable {
  var now: @Sendable () -> Date = { Date() }
  var timeZone: TimeZone = .current

  func today() -> LocalDate { LocalDate(now(), in: timeZone) }

  func timestamp() -> String {
    now().formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
  }
}
