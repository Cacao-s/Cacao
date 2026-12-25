import SwiftUI
import UIKit

struct Repositories {
  let members: MemberRepository
  let ledger: LedgerRepository
  let goals: GoalRepository
  let tasks: TaskRepository
  let allowance: AllowanceRepository

  init(_ db: AppDatabase, clock: AppClock) {
    members = MemberRepository(db: db, clock: clock)
    ledger = LedgerRepository(db: db, clock: clock)
    goals = GoalRepository(db: db, ledger: ledger, clock: clock)
    tasks = TaskRepository(db: db, ledger: ledger, clock: clock)
    allowance = AllowanceRepository(db: db, clock: clock)
  }
}

@MainActor
@Observable
final class AppModel {
  var path: [Screen] = []
  var celebration: Celebration?
  private(set) var themeId: String
  var strings = Strings.current
  private(set) var cloud: CloudBackup
  /// Stays true through the recovery code and first kid steps, after the first parent exists.
  private(set) var onboarding = false

  @ObservationIgnored let backups: BackupManager
  @ObservationIgnored let clock: AppClock
  @ObservationIgnored private(set) var data: Repositories
  @ObservationIgnored private let preferences: DevicePreferences
  @ObservationIgnored private var cache: [String: Any] = [:]
  @ObservationIgnored private var backgroundSince: Date?
  @ObservationIgnored private var lockWatch = UIBackgroundTaskIdentifier.invalid
  private var revision = 0

  init(
    directory: URL = .applicationSupportDirectory, preferences: DevicePreferences = .init(),
    clock: AppClock = AppClock()
  ) {
    self.preferences = preferences
    self.clock = clock
    let migrations = ["001_init", "002_task_proposal", "003_elder_side"].map { name in
      guard let url = Bundle.main.url(forResource: name, withExtension: "sql"),
        let sql = try? String(contentsOf: url, encoding: .utf8)
      else { fatalError("Missing \(name).sql") }
      return sql
    }
    do {
      backups = try BackupManager(
        directory: directory, migrations: migrations,
        appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
          as? String ?? "")
    } catch {
      fatalError("Database open failed: \(error)")
    }
    data = Repositories(backups.database, clock: clock)
    themeId = preferences.themeId
    cloud = CloudBackup(preferences: preferences)
    onboarding = data.members.members().isEmpty
    NotificationCenter.default.addObserver(
      forName: UIApplication.protectedDataWillBecomeUnavailableNotification, object: nil,
      queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.lockParentMode() }
    }
  }

  // MARK: Data

  func changed() {
    cache.removeAll()
    revision += 1
  }

  private func query<T>(_ key: String, _ load: () -> T) -> T {
    _ = revision
    if let hit = cache[key] as? T { return hit }
    let value = load()
    cache[key] = value
    return value
  }

  var members: [Member] { query("members") { data.members.members() } }
  var parents: [Member] { members.filter { $0.role == .parent } }
  var children: [Member] { members.filter { $0.role == .child } }
  var givers: [Member] { members.filter { $0.role != .child } }
  var elderSides: [String: String] { query("sides") { data.members.elderSides() } }

  func member(_ id: String?) -> Member? { members.first { $0.id == id } }
  func name(_ id: String?) -> String { member(id)?.name ?? "" }

  func balances(_ child: String) -> Balances {
    query("balances-\(child)") { data.ledger.balances(child) }
  }

  func entries(_ child: String, _ account: Account) -> [LedgerEntry] {
    query("entries-\(child)-\(account)") { data.ledger.entries(child, account) }
  }

  func latestGift(_ child: String) -> LedgerEntry? {
    query("gift-\(child)") { data.ledger.latestGift(child) }
  }

  func goals(_ child: String) -> [GoalView] {
    query("goals-\(child)") { data.goals.views(child) }
  }

  func pendingTasks(_ child: String?) -> [ChoreTask] {
    query("tasks-\(child ?? "all")") { data.tasks.pending(childId: child) }
  }

  func proposals(_ child: String?) -> [TaskProposal] {
    query("proposals-\(child ?? "all")") { data.tasks.proposals(childId: child) }
  }

  func completedTasks(_ child: String) -> [ChoreTask] {
    query("done-\(child)") { data.tasks.completed(childId: child) }
  }

  func schedules(_ child: String) -> [AllowanceSchedule] {
    query("schedules-\(child)") { data.allowance.schedules(child) }
  }

  func growth(_ child: Member, age: Int) -> Growth {
    query("growth-\(child.id)-\(age)") {
      guard let birthday = child.birthDate else {
        return Growth(saved: 0, tasksDone: 0, goalsDone: 0)
      }
      let year = ageYear(birthday: birthday, age: age)
      return data.ledger.growth(child.id, from: year.from, to: year.to)
    }
  }

  // MARK: Navigation

  func finishOnboarding() { onboarding = false }

  func open(_ screen: Screen) { path.append(screen) }
  func back() { _ = path.popLast() }

  func select(_ member: Member) {
    switch member.role {
    case .parent: open(.pin(.parent(member.id)))
    case .child: open(member.hasPassword ? .pin(.child(member.id)) : .childHome(member.id))
    case .elder: break
    }
  }

  // MARK: PIN

  func secondsToWait(_ key: String) -> Int {
    AttemptLimiter.remainingSeconds(preferences.attempts(key), now: Date())
  }

  func attempt<T>(_ key: String, _ check: () -> T?) -> T? {
    let state = preferences.attempts(key)
    guard AttemptLimiter.remainingSeconds(state, now: Date()) == 0 else { return nil }
    let result = check()
    preferences.save(
      result == nil ? AttemptLimiter.onFailure(state, now: Date()) : AttemptState(), for: key)
    return result
  }

  func submit(_ pin: String, for purpose: PinPurpose) -> Bool {
    attempt(purpose.limiterKey) { () -> Bool? in
      switch purpose {
      case .parent(let id):
        guard data.members.verifyPin(id, pin) else { return nil }
        path = [.parentHome(id)]
      case .anyParent:
        guard let parent = data.members.parent(forPin: pin) else { return nil }
        path = [.parentHome(parent.id)]
      case .child(let id):
        guard data.members.verifyChildPassword(id, pin) else { return nil }
        path = [.childHome(id)]
      case .verifyTask(let taskId):
        guard let parent = data.members.parent(forPin: pin) else { return nil }
        let task = data.tasks.task(taskId)
        if data.tasks.complete(taskId, verifiedBy: parent.id) == .ok, let task {
          celebration = .taskDone(task.title, reward: task.rewardAmount)
        }
        changed()
        back()
      }
      return true
    } ?? false
  }

  // MARK: Device settings

  var theme: Theme { Theme.all.first { $0.id == themeId } ?? .cocoaMilk }

  func setTheme(_ id: String) {
    themeId = id
    preferences.themeId = id
  }

  var soundOn: Bool {
    get {
      access(keyPath: \.soundOn)
      return preferences.soundOn
    }
    set { withMutation(keyPath: \.soundOn) { preferences.soundOn = newValue } }
  }

  var language: AppLanguage {
    get {
      access(keyPath: \.language)
      return preferences.language
    }
    set {
      withMutation(keyPath: \.language) { preferences.language = newValue }
      strings = .current
    }
  }

  // MARK: Backup

  func restore(_ backup: Data, password: String?) throws {
    defer { reload() }
    try backups.restore(backup, password: password)
    path = []
  }

  func restorePreImport() throws {
    defer { reload() }
    try backups.restorePreImport()
    path = []
  }

  func backUpNow(interactive: Bool = true) async {
    await cloud.backUp(interactive: interactive) { try self.backups.snapshot() }
  }

  private func reload() {
    data = Repositories(backups.database, clock: clock)
    changed()
    onboarding = members.isEmpty
  }

  // MARK: Foreground and lock

  func lockParentMode() {
    if path.contains(where: \.opensParentMode) { path = [] }
    endLockWatch()
  }

  func didEnterBackground() {
    backgroundSince = Date()
    guard path.contains(where: \.opensParentMode), lockWatch == .invalid else { return }
    lockWatch = UIApplication.shared.beginBackgroundTask { [weak self] in self?.endLockWatch() }
  }

  func didBecomeActive() {
    endLockWatch()
    if let since = backgroundSince, Date().timeIntervalSince(since) > 60 { lockParentMode() }
    backgroundSince = nil
    if data.allowance.backfillAll() > 0 { changed() }
    if cloud.isDue { Task { await backUpNow(interactive: false) } }
  }

  private func endLockWatch() {
    guard lockWatch != .invalid else { return }
    UIApplication.shared.endBackgroundTask(lockWatch)
    lockWatch = .invalid
  }
}
