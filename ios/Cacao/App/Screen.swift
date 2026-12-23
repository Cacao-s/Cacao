enum PinPurpose: Hashable {
  case parent(String)
  case anyParent
  case child(String)
  case verifyTask(taskId: String)

  var limiterKey: String {
    switch self {
    case .parent(let id), .child(let id): id
    case .anyParent, .verifyTask: Self.anyParentKey
    }
  }

  static let anyParentKey = "any_parent"
}

/// `parent` is nil on the screens parents and children share when a child opened them.
enum Screen: Hashable {
  case pin(PinPurpose)
  case forgotPin(parent: String)
  case parentHome(String)
  case childOverview(parent: String, child: String)
  case addIncome(parent: String, child: String)
  case payout(parent: String, child: String)
  case ledger(parent: String, child: String)
  case allowance(parent: String, child: String)
  case tasks(parent: String, child: String?)
  case newTask(parent: String, child: String?)
  case settings(parent: String)
  case family(parent: String)
  case backup(parent: String)
  case childHome(String)
  case childPassword(String)
  case childTasks(String)
  case goals(child: String, parent: String?)
  case goalDetail(child: String, goal: String, parent: String?)
  case newGoal(child: String, parent: String?)
  case wallet(child: String, parent: String?)
  case growth(child: String, parent: String?)

  var opensParentMode: Bool {
    switch self {
    case .parentHome, .forgotPin: true
    default: false
    }
  }
}

enum Celebration: Equatable {
  case goalReached(String)
  case taskDone(String, reward: Int)
}
