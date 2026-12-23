import Foundation
import GRDB

final class AppDatabase: Sendable {
  static let schemaVersion = 3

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

  func read<T>(_ block: (Database) throws -> T) -> T {
    do { return try queue.read(block) } catch { fatalError("Database read failed: \(error)") }
  }

  func write<T>(_ block: (Database) throws -> T) -> T {
    do { return try queue.write(block) } catch { fatalError("Database write failed: \(error)") }
  }
}

func newId() -> String { UUID().uuidString.lowercased() }
