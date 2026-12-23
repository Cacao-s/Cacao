import SwiftUI

struct GrowthView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  @State private var picked: Int?
  let childId: String
  let parentId: String?

  var body: some View {
    if let child = model.member(childId), let birthday = child.birthDate {
      let current = max(birthday.fullYears(until: model.clock.today()), 0)
      let age = picked ?? current
      let growth = model.growth(child, age: age)
      Page(title: strings(.growthTitle)) {
        FlowLayout {
          ForEach([current, current - 1].filter { $0 >= 0 }, id: \.self) { year in
            Chip(
              text: strings(.growthAgeYear, year), selected: year == age, id: "growth_age_\(year)"
            ) {
              withAnimation(.snappy(duration: 0.25)) { picked = year }
            }
          }
        }
        Amount(
          label: strings(.growthSaved), value: money(growth.saved), id: "growth_saved", size: 48,
          style: .largeTitle, color: theme.colors.onPrimary
        )
        .padding(22)
        .card(fill: theme.colors.primary)
        HStack(spacing: 12) {
          stat(.growthTasks, growth.tasksDone, "growth_tasks")
          stat(.growthGoals, growth.goalsDone, "growth_goals")
        }
        Note(strings(.growthHint))
      }
    }
  }

  private func stat(_ label: StringKey, _ count: Int, _ id: String) -> some View {
    Amount(label: strings(label), value: strings(.growthCount, count), id: id, size: 28)
      .padding(16)
      .card()
  }
}
