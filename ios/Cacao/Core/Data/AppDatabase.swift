import Foundation
import GRDB

final class AppDatabase: Sendable {
  static let migrationNames = [
    "001_init", "002_task_proposal", "003_elder_side", "004_fixed_ids",
  ]
  static let schemaVersion = migrationNames.count

  let queue: DatabaseQueue

  init(path: String?, migrations: [String]) throws {
    precondition(migrations.count == Self.schemaVersion)
    queue = try path.map { try DatabaseQueue(path: $0) } ?? DatabaseQueue()
    try queue.write { db in
      let current = try Int.fetchOne(db, sql: "PRAGMA user_version") ?? 0
      guard current <= Self.schemaVersion else { throw SchemaError.newerThanApp(current) }
      for version in current..<Self.schemaVersion {
        try db.execute(sql: migrations[version])
        try db.execute(sql: "PRAGMA user_version = \(version + 1)")
      }
    }
  }

  enum SchemaError: Error { case newerThanApp(Int) }

  /// `script` is shared/sync/merge.sql. Nothing changes when it throws.
  func merge(_ other: String, script: String) throws {
    try queue.writeWithoutTransaction { db in
      try db.execute(sql: "ATTACH DATABASE ? AS other", arguments: [other])
      defer { try? db.execute(sql: "DETACH DATABASE other") }
      try db.inTransaction {
        try db.execute(sql: script)
        return .commit
      }
    }
  }

  func sharesParent(with other: String) throws -> Bool {
    let theirs = try DatabaseQueue(path: other).read {
      try String.fetchSet($0, sql: "SELECT id FROM member WHERE role = 'parent'")
    }
    let mine = read { try String.fetchSet($0, sql: "SELECT id FROM member WHERE role = 'parent'") }
    return !mine.isDisjoint(with: theirs)
  }

  func read<T>(_ block: (Database) throws -> T) -> T {
    do { return try queue.read(block) } catch { fatalError("Database read failed: \(error)") }
  }

  func write<T>(_ block: (Database) throws -> T) -> T {
    do { return try queue.write(block) } catch { fatalError("Database write failed: \(error)") }
  }
}

func newId() -> String { UUID().uuidString.lowercased() }
