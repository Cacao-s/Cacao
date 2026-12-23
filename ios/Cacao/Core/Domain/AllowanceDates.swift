enum Period: String, CaseIterable, Decodable, Sendable {
  case daily, weekly, biweekly, monthly
}

enum AllowanceDates {
  static func due(
    period: Period, weekday: Int?, monthDay: Int?,
    activeFrom: LocalDate, from: LocalDate, to: LocalDate
  ) -> [LocalDate] {
    let start = max(from, activeFrom)
    guard start <= to else { return [] }
    switch period {
    case .daily:
      return Array(sequence(from: start, to: to) { $0.adding(days: 1) })
    case .weekly:
      guard let weekday else { return [] }
      return Array(sequence(from: next(weekday, from: start), to: to) { $0.adding(days: 7) })
    case .biweekly:
      guard let weekday else { return [] }
      return sequence(from: next(weekday, from: activeFrom), to: to) { $0.adding(days: 14) }
        .filter { $0 >= start }
    case .monthly:
      guard let monthDay else { return [] }
      return sequence(from: start.with(day: 1), to: to) { $0.adding(months: 1) }
        .map { $0.with(day: min(monthDay, $0.lengthOfMonth)) }
        .filter { $0 >= start && $0 <= to }
    }
  }

  private static func sequence(
    from first: LocalDate, to last: LocalDate, step: @escaping (LocalDate) -> LocalDate
  ) -> some Sequence<LocalDate> {
    Swift.sequence(first: first, next: step).prefix { $0 <= last }
  }

  private static func next(_ weekday: Int, from date: LocalDate) -> LocalDate {
    date.adding(days: (weekday - date.isoWeekday + 7) % 7)
  }
}
