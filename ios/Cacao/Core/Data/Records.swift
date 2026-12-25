import GRDB

protocol StoredRow: FetchableRecord, Decodable, Sendable {}

extension StoredRow {
  static var databaseColumnDecodingStrategy: DatabaseColumnDecodingStrategy {
    .convertFromSnakeCase
  }
}

extension Account: DatabaseValueConvertible {}

enum Role: String, Decodable, Sendable { case parent, elder, child }

struct Member: StoredRow, Identifiable, Hashable {
  let id: String
  let role: Role
  let name: String
  let birthday: String?
  let avatarColor: String
  let pinHash: String?
  let recoveryHash: String?
  let passwordHash: String?

  var birthDate: LocalDate? { birthday.flatMap { LocalDate($0) } }
  var hasPassword: Bool { passwordHash != nil }
}

struct Goal: StoredRow, Identifiable, Equatable {
  let id: String
  let childId: String
  let name: String
  let targetAmount: Int
  let priority: Double
  let fillEnabled: Bool
  let deletedAt: String?
}

struct GoalEvent: StoredRow {
  let goalId: String
  let kind: String
  let amount: Int?
  let ledgerGroupId: String?
}

struct LedgerEntry: StoredRow, Identifiable, Equatable {
  let id: String
  let groupId: String
  let childId: String
  let account: Account
  let kind: String
  let amount: Int
  let occurredOn: String
  let sourceId: String?
  let goalId: String?
  let note: String?
  let message: String?
  let voided: Bool

  init(row: Row) throws {
    id = row["id"]
    groupId = row["group_id"]
    childId = row["child_id"]
    account = row["account"]
    kind = row["kind"]
    amount = row["amount"]
    occurredOn = row["occurred_on"]
    sourceId = row["source_id"]
    goalId = row["goal_id"]
    note = row["note"]
    message = row["message"]
    voided = row["voided"]
  }
}

struct LedgerSum: StoredRow {
  let account: Account
  let kind: String
  let goalId: String?
  let amount: Int
}

struct AllowanceSchedule: StoredRow, Identifiable, Equatable {
  let id: String
  let childId: String
  let sourceId: String
  let amount: Int
  let period: Period
  let weekday: Int?
  let monthDay: Int?
  let activeFrom: String
  let paused: Bool
  let deletedAt: String?
}

struct ChoreTask: StoredRow, Identifiable, Equatable {
  let id: String
  let childId: String
  let title: String
  let rewardAmount: Int
  let issuerId: String
  let deletedAt: String?
}

struct TaskProposal: StoredRow, Identifiable, Equatable {
  let id: String
  let childId: String
  let title: String
  let deletedAt: String?
}
