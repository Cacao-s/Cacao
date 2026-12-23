import SwiftUI

private struct AllowanceDraft: Hashable {
  var editing: String?
  var sourceId: String
  var amount = ""
  var period = Period.weekly
  var weekday: Int?
  var monthDay = ""
  var startDate = ""
}

struct AllowanceView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  @State private var editing: AllowanceDraft?
  let parentId: String
  let childId: String

  var body: some View {
    let schedules = model.schedules(childId)
    Page(title: strings(.allowanceTitle), caption: model.name(childId)) {
      Note(strings(.allowanceHint))
      if schedules.isEmpty, editing == nil {
        EmptyNote(text: strings(.allowanceEmpty), icon: "calendar.badge.clock")
      }
      ForEach(schedules) { schedule in row(schedule) }
      if let editing {
        AllowanceForm(draft: editing, childId: childId) { self.editing = nil }
          .id(editing)
      } else {
        Button(strings(.allowanceNew)) { editing = AllowanceDraft(sourceId: parentId) }
          .buttonStyle(schedules.isEmpty ? .filled : .outlined)
          .accessibilityIdentifier("allowance_new")
      }
    }
  }

  private func row(_ schedule: AllowanceSchedule) -> some View {
    let source = model.name(schedule.sourceId)
    return HStack(spacing: 8) {
      Button {
        editing = AllowanceDraft(
          editing: schedule.id, sourceId: schedule.sourceId, amount: String(schedule.amount),
          period: schedule.period, weekday: schedule.weekday,
          monthDay: schedule.monthDay.map(String.init) ?? "")
      } label: {
        VStack(alignment: .leading, spacing: 4) {
          HStack(spacing: 8) {
            Text(source).font(.body.weight(.semibold))
            Text(money(schedule.amount)).font(theme.display(20, relativeTo: .body))
          }
          .foregroundStyle(theme.colors.onSurface)
          HStack(spacing: 8) {
            Note(summary(schedule))
            Pill(
              text: strings(schedule.paused ? .allowancePaused : .allowanceActive),
              highlighted: !schedule.paused)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityHint(strings(.taskEdit))
      .accessibilityIdentifier("schedule_\(source)_\(schedule.amount)")
      Button(strings(schedule.paused ? .allowanceResume : .allowancePause)) {
        model.data.allowance.setPaused(schedule.id, !schedule.paused)
        model.changed()
      }
      .buttonStyle(.quiet)
      .accessibilityIdentifier("schedule_toggle_\(source)_\(schedule.amount)")
    }
    .padding(16)
    .card()
  }

  private func summary(_ schedule: AllowanceSchedule) -> String {
    switch schedule.period {
    case .daily: strings(.periodDaily)
    case .weekly, .biweekly:
      strings(
        .allowanceSummaryWeekly, strings.label(schedule.period),
        strings.weekdays[(schedule.weekday ?? 1) - 1])
    case .monthly: strings(.allowanceSummaryMonthly, schedule.monthDay ?? 1)
    }
  }
}

private struct AllowanceForm: View {
  @Environment(AppModel.self) private var model
  @Environment(\.strings) private var strings
  @State private var draft: AllowanceDraft
  @State private var error: StringKey?
  let childId: String
  let done: () -> Void

  init(draft: AllowanceDraft, childId: String, done: @escaping () -> Void) {
    _draft = State(initialValue: draft)
    self.childId = childId
    self.done = done
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      MemberChips(
        label: strings(.incomeSourceLabel), members: model.givers,
        selection: [draft.sourceId], idPrefix: "allowance_source_"
      ) { draft.sourceId = $0 }
      Field(
        label: strings(.amountLabel), text: $draft.amount, id: "allowance_amount",
        kind: .amount(digits: 6))
      ChipGroup(label: strings(.allowancePeriod)) {
        ForEach(Period.allCases, id: \.self) { period in
          Chip(
            text: strings.label(period), selected: period == draft.period,
            id: "period_\(period.rawValue)"
          ) { draft.period = period }
        }
      }
      switch draft.period {
      case .weekly, .biweekly:
        ChipGroup(label: strings(.allowanceWeekday)) {
          ForEach(1...7, id: \.self) { day in
            Chip(
              text: strings.weekdays[day - 1], selected: day == draft.weekday,
              id: "weekday_\(day)"
            ) { draft.weekday = day }
          }
        }
      case .monthly:
        Field(
          label: strings(.allowanceMonthDay), text: $draft.monthDay, id: "allowance_month_day",
          kind: .digits(2))
      case .daily: EmptyView()
      }
      if draft.editing == nil {
        Field(
          label: strings(.allowanceStartLabel), text: $draft.startDate, id: "allowance_start",
          kind: .date)
      }
      ErrorText(error.map { strings($0) })
      Button(strings(.actionSave)) { save() }
        .buttonStyle(.filled)
        .accessibilityIdentifier("allowance_save")
      HStack {
        Button(strings(.actionCancel), action: close).buttonStyle(.quiet)
        if let id = draft.editing {
          Spacer()
          Button(strings(.taskDelete)) {
            model.data.allowance.delete(id)
            model.changed()
            close()
          }
          .buttonStyle(.quietDestructive)
          .accessibilityIdentifier("allowance_delete")
        }
      }
      .frame(maxWidth: .infinity)
    }
    .padding(16)
    .card()
  }

  private func close() {
    dismissKeyboard()
    done()
  }

  private func save() {
    let repository = model.data.allowance
    let start = draft.startDate.isBlank ? nil : DateInput.parse(draft.startDate)
    if !draft.startDate.isBlank, start.map(repository.validStart) != true {
      error = .allowanceStartInvalid
      return
    }
    let input = ScheduleInput(
      sourceId: draft.sourceId, amount: Int(draft.amount) ?? 0, period: draft.period,
      weekday: draft.weekday, monthDay: Int(draft.monthDay), startDate: start)
    let ok =
      draft.editing.map { repository.update($0, input) }
      ?? repository.create(childId: childId, input)
    guard ok else {
      error = .allowanceInvalid
      return
    }
    model.changed()
    close()
  }
}

extension Strings {
  fileprivate func label(_ period: Period) -> String {
    switch period {
    case .daily: self(.periodDaily)
    case .weekly: self(.periodWeekly)
    case .biweekly: self(.periodBiweekly)
    case .monthly: self(.periodMonthly)
    }
  }
}
