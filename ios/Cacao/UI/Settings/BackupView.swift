import SwiftUI

struct BackupView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  @State private var importer = ImportFlow()
  @State private var exportPassword = ""
  @State private var document: BackupDocument?
  @State private var exported = false
  @State private var exportFailed: String?
  @State private var showsCloudFiles = false

  var body: some View {
    Page(title: strings(.settingsBackup)) {
      status
      cloudSection
      exportSection
      importSection
    }
    .importsBackup(importer)
    .fileExporter(
      isPresented: Binding(present: $document), document: document, contentType: .cacaoBackup,
      defaultFilename: "cacao-\(model.clock.today())"
    ) { result in
      switch result {
      case .success:
        model.cloud.markBackedUp()
        exported = true
      case .failure(let error): exportFailed = error.localizedDescription
      }
    }
  }

  @ViewBuilder private var status: some View {
    if let last = model.cloud.lastBackup {
      Label(
        strings(.backupLast, strings.moment(last)), systemImage: "checkmark.circle.fill"
      )
      .font(.body.weight(.medium))
      .foregroundStyle(theme.colors.onSurface)
      .accessibilityIdentifier("backup_status_last")
    } else {
      HStack(alignment: .top, spacing: 12) {
        Image(systemName: "exclamationmark.triangle.fill")
          .font(.title3)
          .foregroundStyle(theme.colors.onLocked)
          .frame(width: 40, height: 40)
          .background(theme.colors.locked, in: .circle)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 3) {
          Text(strings(.backupNone))
            .font(.body.weight(.bold))
            .foregroundStyle(theme.colors.onSurface)
            .accessibilityIdentifier("backup_status_none")
          Text(strings(.backupNoneBody))
            .font(.subheadline)
            .foregroundStyle(theme.colors.onSurface.opacity(0.8))
        }
      }
      .padding(16)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(
        theme.colors.locked.opacity(0.22), in: .rect(cornerRadius: theme.shape.radius))
    }
  }

  private var cloudSection: some View {
    section(.backupGoogle) {
      Note(strings(.backupGoogleBody))
      ErrorText(cloudProblem)
      Button {
        Task { await model.backUpNow() }
      } label: {
        HStack(spacing: 10) {
          if model.cloud.busy { ProgressView().tint(theme.colors.onPrimary) }
          Text(strings(model.cloud.enabled ? .backupNow : .backupGoogleEnable))
        }
      }
      .buttonStyle(.filled)
      .disabled(model.cloud.busy)
      .accessibilityIdentifier(model.cloud.enabled ? "cloud_backup_now" : "cloud_enable")
      if model.cloud.enabled {
        Button(strings(.backupGoogleRestore)) {
          showsCloudFiles = true
          Task { await model.cloud.loadFiles() }
        }
        .buttonStyle(.quiet)
        .accessibilityIdentifier("cloud_restore")
        if showsCloudFiles {
          ForEach(model.cloud.files) { file in
            Button {
              Task {
                if let contents = await model.cloud.download(file) { importer.start(contents) }
              }
            } label: {
              HStack {
                Text(file.createdAt.map(strings.moment) ?? file.name)
                  .foregroundStyle(theme.colors.onSurface)
                Spacer()
                Chevron()
              }
              .frame(minHeight: 44)
              .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("cloud_file")
          }
        }
        Button(strings(.backupGoogleDisable)) {
          showsCloudFiles = false
          model.cloud.disable()
        }
        .buttonStyle(.quietDestructive)
        .accessibilityIdentifier("cloud_disable")
      }
    }
  }

  private var cloudProblem: String? {
    switch model.cloud.problem {
    case nil: nil
    case .notConfigured: strings(.backupNotConfigured)
    case .signInAgain: strings(.backupSignInAgain)
    case .other(let detail): strings(.backupError, detail)
    }
  }

  private var exportSection: some View {
    section(.backupExport) {
      Field(
        label: strings(.backupPasswordOptional), text: $exportPassword, id: "export_password",
        kind: .password)
      if !exportPassword.isEmpty { ErrorText(strings(.backupPasswordWarning)) }
      ErrorText(exportFailed)
      Button(strings(.backupExport)) {
        dismissKeyboard()
        exported = false
        exportFailed = nil
        do {
          document = BackupDocument(
            contents: try model.backups.snapshot(
              password: exportPassword.isEmpty ? nil : exportPassword))
        } catch {
          exportFailed = error.localizedDescription
        }
      }
      .buttonStyle(.outlined)
      .accessibilityIdentifier("backup_export")
      if exported {
        Label(strings(.backupExported), systemImage: "checkmark")
          .font(.subheadline.weight(.medium))
          .foregroundStyle(theme.colors.onSurface)
      }
    }
  }

  private var importSection: some View {
    section(.backupImport) {
      ErrorText(importer.message(strings))
      Button(strings(.backupImport)) { importer.picking = true }
        .buttonStyle(.outlined)
        .accessibilityIdentifier("backup_import")
      if model.backups.hasPreImportBackup {
        Button(strings(.backupRestorePrevious)) { try? model.restorePreImport() }
          .buttonStyle(.quiet)
          .accessibilityIdentifier("backup_restore_previous")
      }
    }
  }

  private func section(_ title: StringKey, @ViewBuilder content: () -> some View) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      SectionTitle(strings(title))
      content()
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .card()
  }
}
