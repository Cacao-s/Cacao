import Foundation
import GRDB

struct MemberRepository {
  let db: AppDatabase
  var clock = AppClock()

  private static let palette = ["peach", "mint", "lilac", "sky", "butter", "rose"]

  func members() -> [Member] {
    db.read {
      try Member.fetchAll(
        $0, sql: "SELECT * FROM member WHERE deleted_at IS NULL ORDER BY sort_order, created_at")
    }
  }

  func member(_ id: String) -> Member? {
    db.read { try Member.fetchOne($0, sql: "SELECT * FROM member WHERE id = ?", arguments: [id]) }
  }

  func createParent(name: String, pin: String) -> (id: String, recoveryCode: String) {
    let code = RecoveryCode.generate()
    let id = insert(
      .parent, name: name, birthday: nil, pinHash: PinHasher.hash(pin),
      recoveryHash: PinHasher.hash(RecoveryCode.normalize(code)))
    return (id, code)
  }

  @discardableResult
  func createChild(name: String, birthday: LocalDate) -> String {
    insert(.child, name: name, birthday: birthday.description, pinHash: nil, recoveryHash: nil)
  }

  @discardableResult
  func createElder(name: String, parentId: String) -> String {
    let id = insert(.elder, name: name, birthday: nil, pinHash: nil, recoveryHash: nil)
    setElderSide(elderId: id, parentId: parentId)
    return id
  }

  func setElderSide(elderId: String, parentId: String) {
    let time = clock.timestamp()
    db.write {
      try $0.execute(
        sql: """
          INSERT OR REPLACE INTO elder_side(elder_id, parent_id, created_at, updated_at)
          VALUES (?, ?, ?, ?)
          """, arguments: [elderId, parentId, time, time])
    }
  }

  func elderSides() -> [String: String] {
    let rows = db.read { try Row.fetchAll($0, sql: "SELECT elder_id, parent_id FROM elder_side") }
    return Dictionary(uniqueKeysWithValues: rows.map { ($0["elder_id"], $0["parent_id"]) })
  }

  func verifyPin(_ memberId: String, _ pin: String) -> Bool {
    guard let hash = member(memberId)?.pinHash else { return false }
    return PinHasher.verify(pin, against: hash)
  }

  func parent(forPin pin: String) -> Member? {
    members().first { $0.role == .parent && verifyPin($0.id, pin) }
  }

  func resetPin(_ targetId: String, helperId: String, helperPin: String, newPin: String) -> String?
  {
    guard targetId != helperId, verifyPin(helperId, helperPin) else { return nil }
    return replacePin(targetId, newPin)
  }

  func resetPin(_ targetId: String, recoveryInput: String, newPin: String) -> String? {
    guard verifyRecovery(targetId, recoveryInput) else { return nil }
    return replacePin(targetId, newPin)
  }

  func verifyRecovery(_ memberId: String, _ input: String) -> Bool {
    guard let hash = member(memberId)?.recoveryHash else { return false }
    return PinHasher.verify(RecoveryCode.normalize(input), against: hash)
  }

  func verifyChildPassword(_ childId: String, _ password: String) -> Bool {
    guard let hash = member(childId)?.passwordHash else { return true }
    return PinHasher.verify(password, against: hash)
  }

  func setChildPassword(_ childId: String, _ password: String?) {
    update(childId, "password_hash = ?", [password.map(PinHasher.hash)])
  }

  func rename(_ memberId: String, to name: String) -> Bool {
    guard !name.isBlank else { return false }
    update(memberId, "name = ?", [name.trimmed])
    return true
  }

  func regenerateRecovery(_ parentId: String) -> String {
    let code = RecoveryCode.generate()
    update(parentId, "recovery_hash = ?", [PinHasher.hash(RecoveryCode.normalize(code))])
    return code
  }

  private func replacePin(_ memberId: String, _ newPin: String) -> String {
    let code = RecoveryCode.generate()
    update(
      memberId, "pin_hash = ?, recovery_hash = ?",
      [PinHasher.hash(newPin), PinHasher.hash(RecoveryCode.normalize(code))])
    return code
  }

  private func update(_ id: String, _ assignments: String, _ values: [String?]) {
    let arguments = StatementArguments(values) + [clock.timestamp(), id]
    db.write {
      try $0.execute(
        sql: "UPDATE member SET \(assignments), updated_at = ? WHERE id = ?", arguments: arguments)
    }
  }

  private func insert(
    _ role: Role, name: String, birthday: String?, pinHash: String?, recoveryHash: String?
  ) -> String {
    let id = newId()
    let order = members().count
    let time = clock.timestamp()
    db.write {
      try $0.execute(
        sql: """
          INSERT INTO member(id, role, name, birthday, avatar_color, pin_hash, recovery_hash,
            sort_order, created_at, updated_at)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
          """,
        arguments: [
          id, role.rawValue, name.trimmed, birthday, Self.palette[order % Self.palette.count],
          pinHash, recoveryHash, order, time, time,
        ])
    }
    return id
  }
}

extension String {
  var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
  var isBlank: Bool { trimmed.isEmpty }
}
