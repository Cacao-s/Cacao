import SwiftUI

struct ParentHomeView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  let parentId: String

  var body: some View {
    Page(
      title: strings(.childrenTitle), caption: strings(.parentModeHeader, model.name(parentId)),
      titleId: "parent_home_title"
    ) {
      ForEach(model.children) { child in
        Button {
          model.open(.childOverview(parent: parentId, child: child.id))
        } label: {
          row(child)
        }
        .buttonStyle(.pressScale)
        .accessibilityIdentifier("child_row_\(child.name)")
      }
      VStack(spacing: 0) {
        NavRow(
          title: strings(.parentTasks), icon: "checklist", badge: model.proposals(nil).count,
          id: "parent_tasks", screen: .tasks(parent: parentId, child: nil))
        Divider().padding(.leading, 58)
        NavRow(
          title: strings(.settingsTitle), icon: "gearshape", id: "parent_settings",
          screen: .settings(parent: parentId))
      }
      .card()
      .padding(.top, 8)
    }
    .navigationBarBackButtonHidden()
    .toolbar {
      ToolbarItem(placement: .topBarLeading) {
        Button(strings(.logoutParent)) { model.path = [] }
          .fixedSize()
          .accessibilityIdentifier("parent_logout")
      }
    }
  }

  private func row(_ child: Member) -> some View {
    let balances = model.balances(child.id)
    return HStack(spacing: 14) {
      Avatar(member: child, size: 56)
      VStack(alignment: .leading, spacing: 8) {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Text(child.name)
            .font(.title3.weight(.bold))
            .foregroundStyle(theme.colors.onSurface)
          if let birthday = child.birthDate {
            Text(strings(.ageYears, max(birthday.fullYears(until: model.clock.today()), 0)))
              .font(.subheadline)
              .foregroundStyle(theme.colors.muted)
          }
        }
        HStack(spacing: 12) {
          Amount(
            label: strings(.savings), value: money(balances.savings), id: "row_savings", size: 19)
          Amount(
            label: strings(.wallet), value: money(balances.wallet), id: "row_wallet", size: 19)
        }
      }
      Chevron()
    }
    .padding(16)
    .card()
  }
}

struct ChildHomeView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  let childId: String

  var body: some View {
    if let child = model.member(childId) {
      let balances = model.balances(childId)
      Page(title: strings(.childGreeting, child.name), titleId: "child_home_title") {
        HStack(spacing: 12) {
          Amount(
            label: strings(.savings), value: money(balances.savings), id: "child_savings",
            size: 32, color: theme.colors.onPrimary
          )
          .padding(18)
          .card(fill: theme.colors.primary)
          Amount(
            label: strings(.wallet), value: money(balances.wallet), id: "child_wallet", size: 32
          )
          .padding(18)
          .card()
        }
        if let gift { GiftCard(entry: gift) }
        TileGrid(items: tiles)
        passwordButton(child)
      }
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          Button {
            model.open(.pin(.anyParent))
          } label: {
            CuteLock(size: 26)
          }
          .accessibilityLabel(strings(.switchToParent))
          .accessibilityIdentifier("child_lock")
        }
      }
    }
  }

  private var gift: LedgerEntry? {
    model.entries(childId).first {
      !$0.voided && $0.kind.hasPrefix("income_") && $0.sourceId != nil
    }
  }

  private var savedThisYear: String {
    guard let child = model.member(childId), let birthday = child.birthDate else { return "" }
    let age = max(birthday.fullYears(until: model.clock.today()), 0)
    return "\(strings(.growthSaved)) \(money(model.growth(child, age: age).saved))"
  }

  private var tiles: [TileItem] {
    let goal = model.goals(childId).first { $0.state.status != .completed }
    let goalText =
      goal.map { "\($0.goal.name) \($0.saved * 100 / $0.goal.targetAmount)%" }
      ?? strings(.goalsEmpty)
    return [
      TileItem(
        title: strings(.menuGoals), detail: goalText, icon: "target", tint: \.locked,
        id: "tile_goals", screen: .goals(child: childId, parent: nil)),
      TileItem(
        title: strings(.menuTasks),
        detail: strings(.tasksPendingCount, model.pendingTasks(childId).count), icon: "checklist",
        tint: \.secondary, id: "tile_tasks", screen: .childTasks(childId)),
      TileItem(
        title: strings(.menuWallet), detail: strings(.walletAddExpense), icon: "wallet.pass",
        tint: \.primary, id: "tile_wallet", screen: .wallet(child: childId, parent: nil)),
      TileItem(
        title: strings(.menuGrowth), detail: savedThisYear, icon: "leaf.fill",
        tint: \.outline, id: "tile_growth", screen: .growth(child: childId, parent: nil)),
    ]
  }

  @ViewBuilder private func passwordButton(_ child: Member) -> some View {
    if child.hasPassword {
      Button(strings(.childClearPassword), systemImage: "lock.open") {
        model.data.members.setChildPassword(childId, nil)
        model.changed()
      }
      .buttonStyle(.quiet)
      .accessibilityIdentifier("child_clear_password")
    } else {
      Button(strings(.childSetPassword), systemImage: "lock") {
        model.open(.childPassword(childId))
      }
      .buttonStyle(.quiet)
      .accessibilityIdentifier("child_set_password")
    }
  }
}

private struct GiftCard: View {
  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  let entry: LedgerEntry

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: theme.shape.radius, style: .continuous)
    HStack(alignment: .top, spacing: 12) {
      Image(systemName: "gift.fill")
        .font(.title3)
        .foregroundStyle(theme.colors.onLocked)
        .frame(width: 40, height: 40)
        .background(theme.colors.locked, in: .circle)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 4) {
        Text(strings(.giftFrom, model.name(entry.sourceId), money(entry.amount)))
          .font(.body.weight(.semibold))
          .foregroundStyle(theme.colors.onSurface)
        if let message = entry.message {
          Text(strings.quote(message)).font(.subheadline).foregroundStyle(
            theme.colors.onSurface.opacity(0.8))
        }
      }
      .frame(minHeight: 40)
      Spacer(minLength: 0)
    }
    .padding(14)
    .background(theme.colors.locked.opacity(0.22), in: shape)
    .overlay { shape.strokeBorder(theme.colors.outline, lineWidth: theme.shape.border) }
    .accessibilityElement(children: .combine)
  }
}

struct ChildOverviewView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  let parentId: String
  let childId: String

  var body: some View {
    let balances = model.balances(childId)
    Page(title: model.name(childId)) {
      VStack(spacing: 16) {
        Amount(
          label: strings(.savings), value: money(balances.savings), id: "overview_savings",
          size: 44, style: .largeTitle, color: theme.colors.onPrimary)
        HStack(spacing: 8) {
          stat(.locked, balances.locked, "overview_locked", lock: balances.locked > 0)
          stat(.available, balances.available, "overview_available")
          stat(.wallet, balances.wallet, "overview_wallet")
        }
      }
      .padding(20)
      .card(fill: theme.colors.primary)
      ButtonPair {
        Button(strings(.actionAddIncome)) {
          model.open(.addIncome(parent: parentId, child: childId))
        }
        .buttonStyle(.filled)
        .accessibilityIdentifier("overview_income")
        Button(strings(.actionPayout)) { model.open(.payout(parent: parentId, child: childId)) }
          .buttonStyle(.outlined)
          .accessibilityIdentifier("overview_payout")
      }
      TileGrid(items: [
        tile(.goalsTitle, "target", \.locked, "goals", .goals(child: childId, parent: parentId)),
        tile(
          .tasksTitle, "checklist", \.secondary, "tasks", .tasks(parent: parentId, child: childId)),
        tile(
          .overviewHistory, "list.bullet.rectangle", \.primary, "history",
          .ledger(parent: parentId, child: childId)),
        tile(
          .allowanceTitle, "calendar.badge.clock", \.secondary, "allowance",
          .allowance(parent: parentId, child: childId)),
        tile(
          .overviewWallet, "wallet.pass", \.primary, "wallet_history",
          .wallet(child: childId, parent: parentId)),
        tile(
          .growthTitle, "leaf.fill", \.outline, "growth", .growth(child: childId, parent: parentId)),
      ])
    }
  }

  private func stat(_ label: StringKey, _ amount: Int, _ id: String, lock: Bool = false)
    -> some View
  {
    Amount(
      label: strings(label), value: money(amount), id: id, size: 19, style: .body,
      color: theme.colors.onPrimary, lock: lock)
  }

  private func tile(
    _ title: StringKey, _ icon: String, _ tint: KeyPath<ThemeColors, Color> & Sendable,
    _ id: String, _ screen: Screen
  ) -> TileItem {
    TileItem(title: strings(title), icon: icon, tint: tint, id: "overview_\(id)", screen: screen)
  }
}
