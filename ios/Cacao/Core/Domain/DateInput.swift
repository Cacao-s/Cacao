import Foundation

enum DateInput {
  static func parse(_ input: String) -> LocalDate? {
    let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
    let parts: (Substring, Substring, Substring)
    if let m = text.wholeMatch(of: /([0-9]{4})[-\/.]([0-9]{1,2})[-\/.]([0-9]{1,2})/) {
      parts = (m.1, m.2, m.3)
    } else if let m = text.wholeMatch(of: /([0-9]{4})([0-9]{2})([0-9]{2})/) {
      parts = (m.1, m.2, m.3)
    } else {
      return nil
    }
    return LocalDate(year: Int(parts.0)!, month: Int(parts.1)!, day: Int(parts.2)!)
  }

  static func parseBirthday(_ input: String, today: LocalDate) -> LocalDate? {
    parse(input).flatMap { $0 > today ? nil : $0 }
  }
}

func money(_ amount: Int) -> String {
  "$" + amount.formatted(.number.locale(Locale(identifier: "en_US")))
}
