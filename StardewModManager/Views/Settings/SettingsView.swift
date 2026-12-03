import SwiftUI

// MARK: - Settings Tab Enum

enum SettingsTab: String, CaseIterable, Identifiable {
    case general = "General"
    case nexus = "Nexus"
    case about = "About"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .general: L.s("settings_general")
        case .nexus: L.s("settings_nexus")
        case .about: L.s("settings_about")
        }
    }
}

// MARK: - Settings View

struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @State private var selectedTab: SettingsTab = .general

    var body: some View {
        VStack(spacing: 0) {
            StardewSegmentedPicker(selection: $selectedTab, label: { $0.displayName })
                .fixedSize()
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .background(Color.parchment)

            Divider().overlay(Color.stardewDivider)

            ScrollView {
                switch selectedTab {
                case .general:
                    GeneralSettingsTab()
                        .environment(appState)
                case .nexus:
                    NexusSettingsTab()
                        .environment(appState)
                case .about:
                    AboutSettingsTab()
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.parchment)
        .frame(width: 520, height: 460)
    }
}

// MARK: - General Tab

struct GeneralSettingsTab: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var settings = appState.settings
        VStack(alignment: .leading, spacing: 16) {
            // Theme picker
            HStack(spacing: 12) {
                Text(L.s("settings_theme"))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.textDark)
                    .frame(width: 160, alignment: .leading)

                ViewThatFits(in: .horizontal) {
                    StardewSegmentedPicker(selection: $settings.theme, label: { $0.displayName })
                        .fixedSize()
                    Picker(L.s("settings_theme"), selection: $settings.theme) {
                        ForEach(AppTheme.allCases) { theme in
                            Text(theme.displayName).tag(theme)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(L.s("settings_theme"))

                Spacer()
            }

            // Language picker
            HStack(spacing: 12) {
                Text(L.s("settings_language"))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.textDark)
                    .frame(width: 160, alignment: .leading)

                Menu {
                    Button { appState.settings.language = "system" } label: { Text(L.s("settings_language_system")) }
                    Divider()
                    Button { appState.settings.language = "en" } label: { Text("English") }
                    Button { appState.settings.language = "es" } label: { Text("Español") }
                    Button { appState.settings.language = "fr" } label: { Text("Français") }
                    Button { appState.settings.language = "de" } label: { Text("Deutsch") }
                    Button { appState.settings.language = "it" } label: { Text("Italiano") }
                    Button { appState.settings.language = "pt" } label: { Text("Português") }
                    Button { appState.settings.language = "ja" } label: { Text("日本語") }
                    Button { appState.settings.language = "ko" } label: { Text("한국어") }
                    Button { appState.settings.language = "zh-Hans" } label: { Text("简体中文") }
                    Button { appState.settings.language = "ru" } label: { Text("Русский") }
                } label: {
                    Text(languageDisplayName(appState.settings.language))
                }
                .fixedSize()
                .accessibilityLabel(L.s("settings_language"))
                .accessibilityValue(languageDisplayName(appState.settings.language))

                Spacer()
            }

            // Sound effects toggle
            HStack(spacing: 12) {
                Text(L.s("settings_sounds"))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.textDark)
                    .frame(width: 160, alignment: .leading)
                    .accessibilityHidden(true)

                Toggle(L.s("settings_sounds"), isOn: $settings.enableSounds)
                    .toggleStyle(StardewToggleStyle())
                    .labelsHidden()
                    .accessibilityLabel(L.s("settings_sounds"))

                Spacer()
            }

            // SMAPI console toggle
            HStack(spacing: 12) {
                Text(L.s("settings_smapi_console"))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.textDark)
                    .frame(width: 160, alignment: .leading)
                    .accessibilityHidden(true)

                Toggle(L.s("settings_smapi_console"), isOn: $settings.showSMAPIConsole)
                    .toggleStyle(StardewToggleStyle())
                    .labelsHidden()
                    .accessibilityLabel(L.s("settings_smapi_console"))

                Spacer()
            }

            // Game path card
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Text(L.s("settings_game_location"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.textDark)
                        .frame(width: 160, alignment: .leading)

                    Text(appState.settings.gamePath)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Color.textMuted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(appState.settings.gamePath)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Button(L.s("common_browse")) {
                        appState.chooseGameFolder()
                    }
                    .controlSize(.small)
                }
                .padding(14)

                Divider().overlay(Color.stardewDivider)

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) { installationStatus }
                    VStack(alignment: .leading, spacing: 8) { installationStatus }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)

                if let error = appState.smapiInstallError {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(error)
                            .font(.system(size: 12))
                            .foregroundStyle(Color.textDark)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 12) {
                            Button(L.s("common_retry")) { appState.installSMAPI() }
                                .font(.system(size: 12))
                                .tint(Color.actionInk)
                                .buttonStyle(.link)
                            Button(L.s("settings_manual_install")) {
                                if let url = URL(string: "https://smapi.io") {
                                    NSWorkspace.shared.open(url)
                                }
                            }
                            .font(.system(size: 12))
                            .tint(Color.actionInk)
                            .buttonStyle(.link)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.parchmentAlt)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(Color.cardBorder, lineWidth: 1)
                    )
            )

            Button(L.s("settings_auto_detect")) {
                if let path = GamePathDetector.detect() {
                    appState.settings.gamePath = path
                    appState.loadMods()
                }
            }

            Text(L.s("settings_reload_hint"))
                .font(.system(size: 12))
                .foregroundStyle(Color.textMuted)

            Button(L.s("settings_show_welcome")) {
                appState.settings.hasCompletedOnboarding = false
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var installationStatus: some View {
        let valid = appState.settings.isGamePathValid
        let installed = appState.settings.isSMAPIInstalled
        statusLabel(valid ? "settings_game_found" : "settings_game_not_found", ready: valid)
        statusLabel(installed ? "settings_smapi_installed" : "settings_smapi_not_found", ready: installed)
        if !installed {
            if appState.isSMAPIInstalling {
                ProgressView(L.s("settings_installing"))
                    .controlSize(.small)
            } else {
                Button(L.s("settings_install_smapi")) { appState.installSMAPI() }
                    .controlSize(.small)
            }
        }
    }

    private func statusLabel(_ key: String, ready: Bool) -> some View {
        Label {
            Text(L.s(key)).foregroundStyle(Color.textDark)
        } icon: {
            Image(systemName: ready ? "checkmark.circle.fill" : "exclamationmark.circle")
                .foregroundStyle(ready ? Color.actionInk : Color.textMedium)
        }
        .font(.system(size: 12))
    }

    private func languageDisplayName(_ code: String) -> String {
        switch code {
        case "en": "English"
        case "es": "Español"
        case "fr": "Français"
        case "de": "Deutsch"
        case "it": "Italiano"
        case "pt": "Português"
        case "ja": "日本語"
        case "ko": "한국어"
        case "zh-Hans": "简体中文"
        case "ru": "Русский"
        default: L.s("settings_language_system")
        }
    }

}

// MARK: - Nexus Tab

struct NexusSettingsTab: View {
    @Environment(AppState.self) private var appState
    @State private var apiKeyInput = ""
    @State private var isValidating = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(spacing: 0) {
                if appState.settings.isAPIKeyValidated {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Color.stardewGreen)
                            .frame(width: 8, height: 8)
                        Text(L.s("onboarding_connected"))
                            .font(.stardew(size: 16))
                            .foregroundStyle(Color.stardewGreen)
                        if let name = appState.settings.nexusUserName {
                            Text(L.s("onboarding_nexus_as", name))
                                .font(.stardew(size: 14))
                                .foregroundStyle(Color.textMuted)
                        }
                        if appState.settings.isNexusPremium {
                            Text(L.s("onboarding_premium"))
                                .font(.stardew(size: 12))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Color.stardewOrange.opacity(0.2))
                                .foregroundStyle(Color.stardewOrange)
                                .clipShape(Capsule())
                        }
                    }
                    .padding(14)

                    Divider().overlay(Color.stardewDivider)

                    HStack {
                        Button {
                            appState.settings.nexusAPIKey = nil
                            appState.settings.isAPIKeyValidated = false
                            appState.settings.nexusUserName = nil
                            appState.settings.isNexusPremium = false
                        } label: {
                            Text(L.s("settings_disconnect"))
                                .font(.stardew(size: 14))
                                .foregroundStyle(Color.stardewRed)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 4)
                                        .stroke(Color.stardewRed, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                    .padding(14)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(L.s("settings_nexus_api"))
                            .font(.stardew(size: 16))
                            .foregroundStyle(Color.textDark)

                        SecureField(L.s("settings_nexus_placeholder"), text: $apiKeyInput)
                            .font(.stardew(size: 14))
                            .textFieldStyle(.roundedBorder)

                        HStack(spacing: 12) {
                            Button {
                                isValidating = true
                                Task {
                                    await appState.validateNexusAPIKey(apiKeyInput)
                                    isValidating = false
                                }
                            } label: {
                                Text(L.s("nexus_validate"))
                                    .font(.stardew(size: 14))
                                    .foregroundStyle(Color.textDark)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 4)
                                    .background(
                                        RoundedRectangle(cornerRadius: 4)
                                            .fill(Color.accentGold)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 4)
                                                    .stroke(Color.accentGoldBorder, lineWidth: 1)
                                            )
                                    )
                            }
                            .buttonStyle(.plain)
                            .disabled(apiKeyInput.isEmpty || isValidating)
                            .opacity(apiKeyInput.isEmpty || isValidating ? 0.5 : 1)

                            Button(L.s("nexus_get_key")) {
                                if let url = URL(string: "https://www.nexusmods.com/users/myaccount?tab=api+access") {
                                    NSWorkspace.shared.open(url)
                                }
                            }
                            .font(.stardew(size: 14))
                            .foregroundStyle(Color.stardewBlue)
                            .buttonStyle(.plain)

                            if isValidating {
                                ProgressView()
                                    .scaleEffect(0.7)
                            }
                        }
                    }
                    .padding(14)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.parchmentAlt)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.stardewDivider, lineWidth: 1)
                    )
            )

            Spacer()
        }
        .padding(24)
    }
}

// MARK: - About Tab

struct AboutSettingsTab: View {
    @Environment(AppState.self) private var appState
    @State private var isChecking = false
    @State private var checkResult: String?
    @State private var checkFailed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(spacing: 0) {
                HStack {
                    Text(L.s("settings_app"))
                        .font(.stardew(size: 16))
                        .foregroundStyle(Color.textMuted)
                        .frame(width: 80, alignment: .leading)
                    Text(L.s("settings_app_name"))
                        .font(.stardew(size: 16))
                        .foregroundStyle(Color.textDark)
                    Spacer()
                }
                .padding(14)

                Divider().overlay(Color.stardewDivider)

                HStack {
                    Text(L.s("settings_version"))
                        .font(.stardew(size: 16))
                        .foregroundStyle(Color.textMuted)
                        .frame(width: 80, alignment: .leading)
                    Text(UpdateService.currentVersion)
                        .font(.stardew(size: 16))
                        .foregroundStyle(Color.textDark)
                    Spacer()
                }
                .padding(14)
            }
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.parchmentAlt)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.stardewDivider, lineWidth: 1)
                    )
            )

            HStack(spacing: 12) {
                Button {
                    isChecking = true
                    checkResult = nil
                    checkFailed = false
                    Task {
                        do {
                            let update = try await UpdateService.checkForUpdate()
                            appState.availableUpdate = update
                            if let update {
                                checkResult = L.s("settings_update_available", update.version)
                            } else {
                                checkResult = L.s("settings_up_to_date")
                            }
                        } catch {
                            // Manual check: surface the failure so the user knows it didn't
                            // just come back "up to date".
                            checkFailed = true
                            checkResult = L.s("settings_check_failed")
                        }
                        isChecking = false
                    }
                } label: {
                    HStack(spacing: 6) {
                        if isChecking {
                            ProgressView()
                                .scaleEffect(0.6)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 12))
                        }
                        Text(L.s("settings_check_updates"))
                            .font(.stardew(size: 16))
                    }
                    .foregroundStyle(Color.textDark)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.accentGold)
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(Color.accentGoldBorder, lineWidth: 1)
                            )
                    )
                }
                .buttonStyle(.plain)
                .disabled(isChecking)

                if let result = checkResult {
                    Text(result)
                        .font(.stardew(size: 14))
                        .foregroundStyle(checkFailed ? Color.stardewRed : (appState.availableUpdate != nil ? Color.stardewOrange : Color.stardewGreen))
                }
            }

            if let update = appState.availableUpdate {
                if appState.isUpdating {
                    HStack(spacing: 8) {
                        ProgressView()
                            .scaleEffect(0.7)
                        Text(L.s("update_downloading"))
                            .font(.stardew(size: 14))
                            .foregroundStyle(Color.textMuted)
                    }
                } else {
                    HStack(spacing: 12) {
                        Button {
                            appState.performAppUpdate()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.down.circle.fill")
                                    .font(.system(size: 12))
                                Text(L.s("settings_update_to", update.version))
                                    .font(.stardew(size: 16))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color.stardewOrange)
                            )
                        }
                        .buttonStyle(.plain)

                        Button(L.s("settings_view_notes")) {
                            if let url = URL(string: update.htmlURL) {
                                NSWorkspace.shared.open(url)
                            }
                        }
                        .font(.stardew(size: 14))
                        .foregroundStyle(Color.stardewBlue)
                        .buttonStyle(.plain)
                    }
                }

                if let error = appState.updateError {
                    Text(error)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.stardewRed)
                }
            }

            Spacer()
        }
        .padding(24)
    }
}
