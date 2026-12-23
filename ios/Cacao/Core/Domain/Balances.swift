enum Account: String, Decodable, Sendable { case savings, wallet }

enum GoalStatus: String, Decodable, Sendable {
  case inProgress = "in_progress"
  case achieved, completed
}

struct LedgerLine: Sendable {
  var groupId: String
  var account: Account
  var kind: String
  var amount: Int
  var goalId: String?
}

struct GoalState: Equatable, Sendable {
  var id: String
  var target: Int
  var priority: Double
  var fillEnabled: Bool
  var status: GoalStatus
  var lockedAmount = 0
  var deleted = false
}

struct GoalProgress: Equatable, Sendable {
  var designated: Int
  var filled: Int
  var achievable: Bool
}

struct Balances: Equatable, Sendable {
  var savings: Int
  var wallet: Int
  var locked: Int
  var available: Int
  var goals: [String: GoalProgress]
}

enum BalanceCalculator {
  static func calculate(lines: [LedgerLine], voidedGroups: Set<String>, goals: [GoalState])
    -> Balances
  {
    let valid = lines.filter { !voidedGroups.contains($0.groupId) }
    let savings = valid.filter { $0.account == .savings }.reduce(0) { $0 + $1.amount }
    let wallet = valid.filter { $0.account == .wallet }.reduce(0) { $0 + $1.amount }

    let active = goals.filter { !$0.deleted }
    let locked = active.filter { $0.status == .achieved }.reduce(0) { $0 + $1.lockedAmount }
    let inProgress = active.filter { $0.status == .inProgress }.sorted { $0.priority < $1.priority }

    var designated: [String: Int] = [:]
    for goal in inProgress {
      let received =
        valid
        .filter {
          $0.account == .savings && $0.kind.hasPrefix("income_") && $0.goalId == goal.id
        }
        .reduce(0) { $0 + $1.amount }
      designated[goal.id] = min(received, goal.target)
    }

    let available = max(0, savings - locked - designated.values.reduce(0, +))
    var pool = available
    var progress: [String: GoalProgress] = [:]
    for goal in inProgress {
      let own = designated[goal.id] ?? 0
      let filled = goal.fillEnabled ? min(goal.target - own, pool) : 0
      pool -= filled
      progress[goal.id] = GoalProgress(
        designated: own, filled: filled, achievable: own + filled >= goal.target)
    }
    return Balances(
      savings: savings, wallet: wallet, locked: locked, available: available, goals: progress)
  }
}
