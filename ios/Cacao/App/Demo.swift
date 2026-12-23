#if DEBUG
  import Foundation

  /// A made-up family for store screenshots and the snapshot tests. Not in Release builds.
  @MainActor
  enum Demo {
    nonisolated static let screens = [
      "welcome", "who", "pin", "parent_home", "overview", "income", "payout", "ledger",
      "allowance", "tasks", "new_task", "settings", "family", "backup", "child_home",
      "child_tasks", "goals", "goal_detail", "new_goal", "wallet", "growth", "celebration",
    ]

    /// `-demo <screen> -demoTheme <id>`, plus the usual `-AppleLanguages "(en)"`.
    static func launchModel() -> AppModel? {
      let arguments = UserDefaults.standard
      guard let screen = arguments.string(forKey: "demo") else { return nil }
      return model(
        screen: screen, theme: arguments.string(forKey: "demoTheme") ?? Theme.cocoaMilk.id,
        language: Strings.current.code)
    }

    static func model(
      screen: String, theme: String, language: String, clock: AppClock = AppClock()
    ) -> AppModel {
      let suite = "demo"
      let store = UserDefaults(suiteName: suite)!
      store.removePersistentDomain(forName: suite)
      let directory = FileManager.default.temporaryDirectory.appending(path: newId())
      if screen != "welcome" {
        let seed = AppModel(
          directory: directory, preferences: DevicePreferences(store: store), clock: clock)
        Family(words: language == "en" ? .english : .chinese, model: seed).fill()
        try? seed.backups.database.queue.close()
      }
      let model = AppModel(
        directory: directory, preferences: DevicePreferences(store: store), clock: clock)
      model.setTheme(theme)
      model.strings = Strings(code: language, thisYear: clock.today().year)
      if screen != "welcome" { open(screen, in: model) }
      return model
    }

    private static func open(_ screen: String, in model: AppModel) {
      let parent = model.parents[0].id
      let child = model.children[0].id
      let goal = model.goals(child)[0]
      let home = [Screen.parentHome(parent)]
      let overview = home + [.childOverview(parent: parent, child: child)]
      let childHome = [Screen.childHome(child)]
      model.path =
        switch screen {
        case "pin": [.pin(.parent(parent))]
        case "parent_home": home
        case "overview": overview
        case "income": overview + [.addIncome(parent: parent, child: child)]
        case "payout": overview + [.payout(parent: parent, child: child)]
        case "ledger": overview + [.ledger(parent: parent, child: child)]
        case "allowance": overview + [.allowance(parent: parent, child: child)]
        case "tasks": home + [.tasks(parent: parent, child: nil)]
        case "new_task": home + [.newTask(parent: parent, child: nil)]
        case "settings": home + [.settings(parent: parent)]
        case "family": home + [.settings(parent: parent), .family(parent: parent)]
        case "backup": home + [.settings(parent: parent), .backup(parent: parent)]
        case "child_home": childHome
        case "child_tasks": childHome + [.childTasks(child)]
        case "goals": childHome + [.goals(child: child, parent: nil)]
        case "goal_detail", "celebration":
          childHome + [.goalDetail(child: child, goal: goal.id, parent: nil)]
        case "new_goal": childHome + [.newGoal(child: child, parent: nil)]
        case "wallet": childHome + [.wallet(child: child, parent: nil)]
        case "growth": childHome + [.growth(child: child, parent: nil)]
        default: []
        }
      if screen == "celebration" { model.celebration = .goalReached(goal.goal.name) }
    }

    private struct Words {
      var mom, dad, grandpa, older, younger: String
      var gift, giftMessage, newYear, book, snack, stickers: String
      var castle, bike, tidy, dishes, trash, plants: String
      var unit: Int

      static let chinese = Words(
        mom: "媽媽", dad: "爸爸", grandpa: "爺爺", older: "小安", younger: "小寶", gift: "月考進步",
        giftMessage: "進步好多，爺爺以你為榮！", newYear: "紅包", book: "故事書", snack: "冰淇淋",
        stickers: "貼紙", castle: "積木城堡", bike: "腳踏車", tidy: "整理房間", dishes: "洗碗", trash: "倒垃圾",
        plants: "幫花澆水", unit: 10)
      static let english = Words(
        mom: "Mom", dad: "Dad", grandpa: "Grandpa", older: "Emma", younger: "Leo",
        gift: "Good grades", giftMessage: "So proud of you!", newYear: "Birthday",
        book: "Storybook",
        snack: "Ice cream", stickers: "Stickers", castle: "Block castle", bike: "New bike",
        tidy: "Tidy my room", dishes: "Wash the dishes", trash: "Take out the trash",
        plants: "Water the plants", unit: 1)
    }

    @MainActor
    private struct Family {
      let words: Words
      let model: AppModel

      func fill() {
        let today = model.clock.today()
        let start = at(-35)
        let mom = start.members.createParent(name: words.mom, pin: "1234").id
        let dad = start.members.createParent(name: words.dad, pin: "4321").id
        let older = start.members.createChild(
          name: words.older, birthday: today.adding(years: -9).adding(days: -120))
        let younger = start.members.createChild(
          name: words.younger, birthday: today.adding(years: -6).adding(days: -45))
        let grandpa = start.members.createElder(name: words.grandpa, parentId: mom)

        income(start, older, 120, from: dad, note: words.newYear)
        income(start, younger, 60, from: dad, note: words.newYear)
        for (child, amount) in [(older, 10), (younger, 5)] {
          _ = start.allowance.create(
            childId: child,
            ScheduleInput(
              sourceId: mom, amount: amount * words.unit, period: .weekly, weekday: 6))
        }
        _ = start.goals.create(
          childId: older, name: words.castle, target: 80 * words.unit, createdBy: older)
        _ = start.goals.create(
          childId: older, name: words.bike, target: 320 * words.unit, createdBy: older)

        let earlier = at(-12)
        _ = earlier.allowance.backfillAll()
        _ = earlier.ledger.payout(
          childId: older, amount: 30 * words.unit, recordedBy: mom, note: words.book)
        task(earlier, words.tidy, 5, issuer: mom, child: older, done: true)

        let recent = at(-2)
        _ = recent.allowance.backfillAll()
        expense(recent, older, 12, words.book)
        expense(recent, older, 4, words.snack)
        expense(at(-1), older, 3, words.stickers)
        task(recent, words.dishes, 3, issuer: mom, child: older, done: true)

        let now = at(0)
        task(now, words.trash, 2, issuer: dad, child: older)
        task(now, words.dishes, 3, issuer: grandpa, child: older)
        task(now, words.tidy, 5, issuer: mom, child: younger)
        _ = now.tasks.propose(childId: younger, title: words.plants)
        _ = now.ledger.addIncome(
          childId: older, amount: 50 * words.unit, sourceId: grandpa, recordedBy: mom,
          note: words.gift, message: words.giftMessage)
      }

      private func at(_ days: Int) -> Repositories {
        let moment = model.clock.now().addingTimeInterval(Double(days) * 86_400)
        return Repositories(
          model.backups.database, clock: AppClock(now: { moment }, timeZone: model.clock.timeZone))
      }

      private func income(
        _ data: Repositories, _ child: String, _ amount: Int, from: String, note: String
      ) {
        _ = data.ledger.addIncome(
          childId: child, amount: amount * words.unit, sourceId: from, recordedBy: from, note: note)
      }

      private func expense(_ data: Repositories, _ child: String, _ amount: Int, _ note: String) {
        _ = data.ledger.addWalletExpense(
          childId: child, amount: amount * words.unit, recordedBy: child, note: note)
      }

      private func task(
        _ data: Repositories, _ title: String, _ reward: Int, issuer: String, child: String,
        done: Bool = false
      ) {
        _ = data.tasks.create(
          title: title, reward: reward * words.unit, issuerId: issuer, childIds: [child],
          createdBy: issuer)
        if done, let id = data.tasks.pending(childId: child).first(where: { $0.title == title })?.id
        {
          _ = data.tasks.complete(id, verifiedBy: issuer)
        }
      }
    }
  }
#endif
