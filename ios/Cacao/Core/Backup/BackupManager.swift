import Foundation
import GRDB

final class BackupManager {
  private(set) var database: AppDatabase
  private let directory: URL
  private let migrations: [String]
  private let mergeScript: String
  private let appVersion: String

  private var databaseURL: URL { directory.appending(path: "cacao.db") }
  private var preImportURL: URL { directory.appending(path: "pre-import.cacao") }

  init(directory: URL, migrations: [String], merge: String, appVersion: String) throws {
    self.directory = directory
    self.migrations = migrations
    mergeScript = merge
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

  func restore(_ backup: Data, password: String?) throws {
    let candidate = temporaryURL()
    defer { try? FileManager.default.removeItem(at: candidate) }
    try unpack(backup, password: password, to: candidate)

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

  /// Adds what another phone of the same family has recorded.
  func merge(_ backup: Data, password: String?) throws {
    let candidate = temporaryURL()
    defer { try? FileManager.default.removeItem(at: candidate) }
    try unpack(backup, password: password, to: candidate)
    guard try database.sharesParent(with: candidate.path) else { throw BackupError.otherFamily }
    try database.merge(candidate.path, script: mergeScript)
  }

  /// Checks and upgrades a copy first, so a bad file never touches the current data.
  private func unpack(_ backup: Data, password: String?, to candidate: URL) throws {
    try BackupCodec.unpack(backup, password: password).write(to: candidate)
    try prepare(candidate)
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
