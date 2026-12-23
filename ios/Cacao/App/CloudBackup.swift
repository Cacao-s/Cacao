import Foundation

@MainActor
@Observable
final class CloudBackup {
  enum Problem: Equatable {
    case notConfigured, signInAgain
    case other(String)
  }

  private(set) var enabled: Bool
  private(set) var lastBackup: Date?
  private(set) var files: [DriveFile] = []
  private(set) var problem: Problem?
  private(set) var busy = false

  @ObservationIgnored private let preferences: DevicePreferences
  @ObservationIgnored private let auth = GoogleAuth()

  init(preferences: DevicePreferences) {
    self.preferences = preferences
    enabled = preferences.cloudEnabled
    lastBackup = preferences.lastBackup
    if !enabled { auth.signOut() }
  }

  var isDue: Bool {
    enabled && !busy
      && Date().timeIntervalSince(lastBackup ?? .distantPast) > 30 * 24 * 60 * 60
  }

  func markBackedUp() {
    lastBackup = Date()
    preferences.lastBackup = lastBackup
  }

  func backUp(interactive: Bool, snapshot: @escaping () throws -> Data) async {
    await run(interactive: interactive) { client in
      let stamp = Date().formatted(
        .verbatim(
          "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits)T\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)\(second: .twoDigits)",
          timeZone: .current, calendar: Calendar(identifier: .gregorian)))
      try await client.upload(name: "cacao-\(stamp).cacao", contents: snapshot())
      self.setEnabled(true)
      self.markBackedUp()
      try await client.prune(keep: 7)
      self.files = try await client.list()
    }
  }

  func loadFiles() async {
    await run(interactive: true) { self.files = try await $0.list() }
  }

  func download(_ file: DriveFile) async -> Data? {
    var contents: Data?
    await run(interactive: true) { contents = try await $0.download(file) }
    return contents
  }

  func disable() {
    setEnabled(false)
    files = []
    problem = nil
    auth.signOut()
  }

  private func setEnabled(_ on: Bool) {
    enabled = on
    preferences.cloudEnabled = on
  }

  private func run(interactive: Bool, _ work: (DriveClient) async throws -> Void) async {
    guard !busy else { return }
    busy = true
    defer { busy = false }
    do {
      try await work(DriveClient(accessToken: auth.accessToken(interactive: interactive)))
      problem = nil
    } catch GoogleAuth.Failure.cancelled {
      problem = nil
    } catch GoogleAuth.Failure.notConfigured {
      problem = .notConfigured
    } catch GoogleAuth.Failure.needsSignIn {
      problem = .signInAgain
    } catch let error as DriveClient.HTTPError {
      if error.status == 401 { auth.forgetAccessToken() }
      problem = .other("HTTP \(error.status)")
    } catch {
      problem = .other(error.localizedDescription)
    }
  }
}
