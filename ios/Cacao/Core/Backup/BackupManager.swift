import Foundation
import GRDB

final class BackupManager {
  private(set) var database: AppDatabase
  private let directory: URL
  private let migrations: [String]
  private let appVersion: String

  private var databaseURL: URL { directory.appending(path: "cacao.db") }
  private var preImportURL: URL { directory.appending(path: "pre-import.cacao") }

  init(directory: URL, migrations: [String], appVersion: String) throws {
    self.directory = directory
    self.migrations = migrations
    self.appVersion = appVersion
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    database = try AppDatabase(
      path: directory.appending(path: "cacao.db").path, migrations: migrations)
  }

  var hasPreImportBackup: Bool { FileManager.default.fileExists(atPath: preImportURL.path) }

  func snapshot(password: String? = nil) throws -> Data {
    let copy = temporaryURL()
    defer { try? FileManager.default.removeItem(at: copy) }
    try database.queue.vacuum(into: copy.path)
    return try BackupCodec.pack(
      database: Data(contentsOf: copy),
      manifest: BackupManifest(
        schemaVersion: AppDatabase.schemaVersion, appVersion: appVersion,
        createdAt: AppClock().timestamp()), password: password)
  }

  /// Checks and upgrades a copy first, so a bad file never touches the current data.
  func restore(_ backup: Data, password: String?) throws {
    let contents = try BackupCodec.unpack(backup, password: password)
    let candidate = temporaryURL()
    defer { try? FileManager.default.removeItem(at: candidate) }
    try contents.write(to: candidate)
    try prepare(candidate)

    try snapshot().write(to: preImportURL, options: .atomic)
    try database.queue.close()
    defer { reopen() }
    for suffix in ["-wal", "-shm", "-journal"] {
      try? FileManager.default.removeItem(atPath: databaseURL.path + suffix)
    }
    _ = try FileManager.default.replaceItemAt(databaseURL, withItemAt: candidate)
  }

  func restorePreImport() throws {
    try restore(Data(contentsOf: preImportURL), password: nil)
  }

  private func prepare(_ file: URL) throws(BackupError) {
    do {
      let candidate = try AppDatabase(path: file.path, migrations: migrations)
      try candidate.queue.read { db in
        guard try String.fetchOne(db, sql: "PRAGMA integrity_check") == "ok" else {
          throw BackupError.notCacao
        }
        _ = try Member.fetchAll(db, sql: "SELECT * FROM member")
      }
      try candidate.queue.close()
    } catch {
      throw .notCacao
    }
  }

  private func reopen() {
    do {
      database = try AppDatabase(path: databaseURL.path, migrations: migrations)
    } catch {
      fatalError("Database reopen failed: \(error)")
    }
  }

  private func temporaryURL() -> URL {
    FileManager.default.temporaryDirectory.appending(path: "\(newId()).db")
  }
}
