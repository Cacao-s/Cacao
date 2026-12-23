import SwiftUI

struct SettingsView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  @Environment(\.dynamicTypeSize) private var typeSize
  let parentId: String

  private static let privacyURL = URL(string: "https://cacao-s.github.io/Cacao/privacy/")!

  var body: some View {
    @Bindable var model = model
    Page(title: strings(.settingsTitle)) {
      SectionTitle(strings(.settingsDevice))
      VStack(alignment: .leading, spacing: 18) {
        VStack(alignment: .leading, spacing: 10) {
          Text(strings(.themeLabel)).font(.subheadline.weight(.medium))
          LazyVGrid(
            columns: Array(
              repeating: GridItem(.flexible(), spacing: 10),
              count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 10
          ) {
            ForEach(Theme.all) { ThemeSwatch(option: $0) }
          }
        }
        ChipGroup(label: strings(.languageLabel)) {
          ForEach(AppLanguage.allCases) { language in
            Chip(
              text: label(language), selected: model.language == language, id: "lang_\(language.id)"
            ) { model.language = language }
          }
        }
        Toggle(strings(.soundLabel), isOn: $model.soundOn)
          .font(.body.weight(.medium))
          .tint(theme.colors.primary)
          .frame(minHeight: 44)
          .accessibilityIdentifier("sound_switch")
        Note(strings(.settingsDeviceNote))
      }
      .foregroundStyle(theme.colors.onSurface)
      .padding(16)
      .card()

      SectionTitle(strings(.settingsFamilyData)).padding(.top, 8)
      VStack(spacing: 0) {
        NavRow(
          title: strings(.familyTitle), icon: "person.2", id: "settings_family",
          screen: .family(parent: parentId))
        Divider().padding(.leading, 58)
        NavRow(
          title: strings(.settingsBackup), icon: "externaldrive.badge.timemachine",
          id: "settings_backup", screen: .backup(parent: parentId))
      }
      .card()

      VStack(spacing: 2) {
        Link(strings(.privacyPolicy), destination: Self.privacyURL)
          .buttonStyle(.quiet)
          .accessibilityIdentifier("settings_privacy")
        Text(verbatim: "Cacao \(version)").font(.footnote).foregroundStyle(theme.colors.muted)
      }
      .frame(maxWidth: .infinity)
      .padding(.top, 8)
    }
  }

  private func label(_ language: AppLanguage) -> String {
    switch language {
    case .system: strings(.languageSystem)
    case .traditionalChinese: "繁體中文"
    case .english: "English"
    }
  }

  private var version: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
  }
}

private struct ThemeSwatch: View {
  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  let option: Theme

  var body: some View {
    let selected = model.themeId == option.id
    let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
    Button {
      withAnimation(.easeOut(duration: 0.25)) { model.setTheme(option.id) }
    } label: {
      VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 6) {
          ForEach([\ThemeColors.primary, \.secondary, \.locked], id: \.self) { color in
            Circle()
              .fill(option.colors[keyPath: color])
              .strokeBorder(option.colors.outline, lineWidth: max(option.shape.border / 2, 0.5))
              .frame(width: 22, height: 22)
          }
          Spacer(minLength: 0)
          if selected {
            Image(systemName: "checkmark.circle.fill")
              .foregroundStyle(option.colors.primary)
              .accessibilityHidden(true)
          }
        }
        Text(option.name(strings))
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(option.colors.onSurface)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      }
      .padding(12)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(option.colors.background, in: shape)
      .overlay {
        shape.strokeBorder(
          selected ? theme.colors.primary : theme.colors.outline, lineWidth: selected ? 3 : 1)
      }
    }
    .buttonStyle(.pressScale)
    .accessibilityAddTraits(selected ? .isSelected : [])
    .accessibilityIdentifier("theme_\(option.id)")
  }
}
