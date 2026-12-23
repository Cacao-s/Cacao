import Foundation

struct DevicePreferences {
  var store = UserDefaults.standard

  var themeId: String {
    get { store.string(forKey: "theme") ?? Theme.cocoaMilk.id }
    nonmutating set { store.set(newValue, forKey: "theme") }
  }

  var soundOn: Bool {
    get { store.object(forKey: "sound") as? Bool ?? true }
    nonmutating set { store.set(newValue, forKey: "sound") }
  }

  var cloudEnabled: Bool {
    get { store.bool(forKey: "cloud") }
    nonmutating set { store.set(newValue, forKey: "cloud") }
  }

  var lastBackup: Date? {
    get { store.object(forKey: "last_backup") as? Date }
    nonmutating set { store.set(newValue, forKey: "last_backup") }
  }

  func attempts(_ key: String) -> AttemptState {
    AttemptState(
      failures: store.integer(forKey: "fail_\(key)"),
      lockedUntil: store.object(forKey: "lock_\(key)") as? Date ?? .distantPast)
  }

  func save(_ state: AttemptState, for key: String) {
    store.set(state.failures, forKey: "fail_\(key)")
    store.set(state.lockedUntil, forKey: "lock_\(key)")
  }

  /// Shared with iOS Settings › Cacao › Language, which writes the same key.
  var language: AppLanguage {
    get {
      let own = store.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")
      guard let first = (own?["AppleLanguages"] as? [String])?.first else { return .system }
      return first.hasPrefix("zh") ? .traditionalChinese : .english
    }
    nonmutating set {
      if newValue == .system {
        store.removeObject(forKey: "AppleLanguages")
      } else {
        store.set([newValue.rawValue], forKey: "AppleLanguages")
      }
    }
  }
}

enum AppLanguage: String, CaseIterable, Identifiable {
  case system
  case traditionalChinese = "zh-Hant"
  case english = "en"

  var id: String { rawValue }
}
