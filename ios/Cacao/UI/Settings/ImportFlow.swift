import SwiftUI
import UniformTypeIdentifiers

/// Pick a file, ask for its password when it has one, then confirm replacing everything.
@MainActor
@Observable
final class ImportFlow {
  var picking = false
  var askingPassword = false
  var confirming = false
  var password = ""
  private(set) var error: StringKey?
  private var backup: Data?

  func message(_ strings: Strings) -> String? { error.map { strings($0) } }

  func start(_ data: Data?) {
    password = ""
    backup = data
    check(password: nil)
  }

  func submitPassword() { check(password: password) }

  func replace(in model: AppModel) {
    guard let backup else { return }
    do {
      try model.restore(backup, password: password.isEmpty ? nil : password)
      self.backup = nil
    } catch {
      self.error = Self.message(for: error)
    }
  }

  private func check(password: String?) {
    error = nil
    guard let backup else {
      error = .importNotCacao
      return
    }
    do {
      _ = try BackupCodec.unpack(backup, password: password)
      confirming = true
    } catch .needsPassword {
      askingPassword = true
    } catch {
      self.error = Self.message(for: error)
    }
  }

  private static func message(for error: any Error) -> StringKey {
    switch error as? BackupError {
    case .wrongPassword: .importWrongPassword
    case .tooNew: .importTooNew
    default: .importNotCacao
    }
  }
}

private struct ImportSteps: ViewModifier {
  @Environment(AppModel.self) private var model
  @Environment(\.strings) private var strings
  @Bindable var flow: ImportFlow

  func body(content: Content) -> some View {
    content
      .fileImporter(isPresented: $flow.picking, allowedContentTypes: [.cacaoBackup, .data]) {
        guard case .success(let url) = $0 else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        flow.start(try? Data(contentsOf: url))
      }
      .alert(strings(.backupPassword), isPresented: $flow.askingPassword) {
        SecureField(strings(.backupPassword), text: $flow.password)
        Button(strings(.actionNext)) { flow.submitPassword() }
        Button(strings(.actionCancel), role: .cancel) {}
      }
      .alert(strings(.backupImportConfirmTitle), isPresented: $flow.confirming) {
        Button(strings(.backupImportReplace), role: .destructive) { flow.replace(in: model) }
        Button(strings(.actionCancel), role: .cancel) {}
      } message: {
        Text(strings(.backupImportConfirmBody))
      }
  }
}

extension View {
  func importsBackup(_ flow: ImportFlow) -> some View { modifier(ImportSteps(flow: flow)) }
}

extension UTType {
  static let cacaoBackup = UTType(exportedAs: "com.zeyanlin.cacao.backup")
}

struct BackupDocument: FileDocument {
  static let readableContentTypes = [UTType.cacaoBackup]
  let contents: Data

  init(contents: Data) { self.contents = contents }

  init(configuration: ReadConfiguration) throws {
    contents = configuration.file.regularFileContents ?? Data()
  }

  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: contents)
  }
}
