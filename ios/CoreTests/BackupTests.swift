import Foundation
import GRDB
import Testing

struct BackupCodecTests {
  private let database = Data("SQLite format 3\0 fake".utf8)
  private let manifest = BackupManifest(
    schemaVersion: 1, appVersion: "0.1.0", createdAt: "2026-11-02T00:00:00Z")

  @Test func plainRoundTrip() throws {
    let packed = try BackupCodec.pack(database: database, manifest: manifest, password: nil)
    #expect(try BackupCodec.unpack(packed, password: nil) == database)
  }

  @Test func passwordIsRequiredAndChecked() throws {
    let packed = try BackupCodec.pack(database: database, manifest: manifest, password: "secret")
    #expect(throws: BackupError.needsPassword) { try BackupCodec.unpack(packed, password: nil) }
    #expect(throws: BackupError.wrongPassword) {
      try BackupCodec.unpack(packed, password: "wrong")
    }
    #expect(try BackupCodec.unpack(packed, password: "secret") == database)
  }

  @Test func rejectsNewerAppsAndGarbage() throws {
    var newer = manifest
    newer.schemaVersion = AppDatabase.schemaVersion + 1
    let packed = try BackupCodec.pack(database: database, manifest: newer, password: nil)
    #expect(throws: BackupError.tooNew) { try BackupCodec.unpack(packed, password: nil) }
    #expect(throws: BackupError.notCacao) {
      try BackupCodec.unpack(Data("not a zip".utf8), password: nil)
    }
  }
}

struct BackupManagerTests {
  let directory = FileManager.default.temporaryDirectory.appending(path: newId())
  let manager: BackupManager
  var members: MemberRepository { MemberRepository(db: manager.database) }

  init() throws {
    manager = try BackupManager(
      directory: directory, migrations: migrations, merge: mergeScript, appVersion: "1.0.0")
  }

  @Test func restoreReplacesEverythingAndCanBeUndone() throws {
    _ = members.createParent(name: "媽媽", pin: "1234")
    let backup = try manager.snapshot(password: "secret")
    _ = members.createParent(name: "爸爸", pin: "4321")

    #expect(throws: BackupError.wrongPassword) { try manager.restore(backup, password: "nope") }
    #expect(members.members().count == 2)

    try manager.restore(backup, password: "secret")
    #expect(members.members().map(\.name) == ["媽媽"])
    #expect(manager.hasPreImportBackup)

    try manager.restorePreImport()
    #expect(members.members().map(\.name) == ["媽媽", "爸爸"])
  }

  @Test func damagedDatabaseLeavesCurrentDataAlone() throws {
    _ = members.createParent(name: "媽媽", pin: "1234")
    let broken = try BackupCodec.pack(
      database: Data("SQLite format 3\0 fake".utf8),
      manifest: BackupManifest(
        schemaVersion: AppDatabase.schemaVersion, appVersion: "1", createdAt: ""), password: nil)
    #expect(throws: BackupError.notCacao) { try manager.restore(broken, password: nil) }
    #expect(members.members().map(\.name) == ["媽媽"])
    #expect(!manager.hasPreImportBackup)
  }

  @Test(arguments: [("android-v3.cacao", nil), ("android-v3-password.cacao", "cacao-pw")])
  func restoresAnAndroidBackup(_ file: String, _ password: String?) throws {
    try manager.restore(
      Data(contentsOf: shared("test-cases/\(file)")), password: password)
    let mom = try #require(members.members().first { $0.role == .parent })
    let child = try #require(members.members().first { $0.role == .child })
    #expect(members.verifyPin(mom.id, "1234"), "the PIN set on Android still works")
    let ledger = LedgerRepository(db: manager.database)
    #expect(ledger.balances(child.id).savings == 1500)
    #expect(
      ledger.addIncome(childId: child.id, amount: 1, sourceId: mom.id, recordedBy: mom.id) == .ok)
    let goals = GoalRepository(db: manager.database, ledger: ledger)
    #expect(goals.views(child.id).map(\.goal.name) == ["樂高"])
  }

  @Test func writesABackupForAndroidToRead() throws {
    guard let folder = ProcessInfo.processInfo.environment["CACAO_IOS_BACKUP_OUT"] else { return }
    let mom = members.createParent(name: "媽媽", pin: "1234").id
    let child = members.createChild(name: "小安", birthday: day("2017-03-12"))
    _ = LedgerRepository(db: manager.database).addIncome(
      childId: child, amount: 1500, sourceId: mom, recordedBy: mom)
    let out = URL(filePath: folder)
    try manager.snapshot().write(to: out.appending(path: "ios-plain.cacao"))
    try manager.snapshot(password: "cacao-pw").write(
      to: out.appending(path: "ios-password.cacao"))
  }
}

struct DriveClientTests {
  @Test func uploadGoesToTheHiddenAppFolder() {
    let body = String(
      decoding: DriveClient.uploadBody(
        name: "cacao-1.cacao", contents: Data("DB".utf8), boundary: "b"), as: UTF8.self)
    #expect(
      body
        == "--b\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n{\"name\":\"cacao-1.cacao\",\"parents\":[\"appDataFolder\"]}\r\n--b\r\nContent-Type: application/octet-stream\r\n\r\nDB\r\n--b--\r\n"
    )
  }
}
