import SwiftUI

struct Strings: Equatable {
  let code: String
  var thisYear = AppClock().today().year

  static var current: Strings {
    let preferred = UserDefaults.standard.stringArray(forKey: "AppleLanguages") ?? []
    let match = Bundle.preferredLocalizations(from: ["en", "zh-Hant"], forPreferences: preferred)
    return Strings(code: match.first ?? "en")
  }

  var locale: Locale { Locale(identifier: code) }

  func callAsFunction(_ key: StringKey, _ arguments: any CVarArg...) -> String {
    let format = bundle.localizedString(forKey: key.rawValue, value: nil, table: nil)
    return arguments.isEmpty ? format : String(format: format, locale: locale, arguments: arguments)
  }

  /// A menu label like "＋新目標" as the title of the page it opens.
  func title(_ key: StringKey) -> String {
    String(self(key).drop { "＋+ ".contains($0) })
  }

  func joined(_ parts: [String?]) -> String {
    parts.compactMap(\.self).joined(separator: code == "en" ? " · " : "・")
  }

  func quote(_ text: String) -> String { code == "en" ? "“\(text)”" : "「\(text)」" }

  /// Monday first.
  var weekdays: [String] {
    guard code == "en" else { return self(.weekdayShort).split(separator: ",").map(String.init) }
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = locale
    let names = calendar.shortWeekdaySymbols
    return Array(names[1...]) + [names[0]]
  }

  func date(_ iso: String) -> String {
    guard let day = LocalDate(iso) else { return iso }
    let noon = DateComponents(
      calendar: Calendar(identifier: .gregorian), year: day.year, month: day.month, day: day.day,
      hour: 12
    ).date!
    let style = Date.FormatStyle(locale: locale, calendar: Calendar(identifier: .gregorian))
    let sameYear = day.year == thisYear
    return noon.formatted(
      sameYear ? style.month().day() : style.year().month().day())
  }

  func moment(_ date: Date) -> String {
    date.formatted(
      Date.FormatStyle(
        date: .abbreviated, time: .shortened, locale: locale,
        calendar: Calendar(identifier: .gregorian)))
  }

  private var bundle: Bundle {
    Bundle.main.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
  }
}

extension EnvironmentValues {
  @Entry var strings = Strings(code: "en")
}
