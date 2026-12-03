import SwiftUI

struct ModDetailView: View {
    let mod: Mod
    var closeShortcut: KeyboardShortcut? = nil
    let close: () -> Void
    @Environment(AppState.self) private var appState

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                Text(mod.manifest.name)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Color.textDark)
                    .lineLimit(2)
                    .help(mod.manifest.name)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button(action: close) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(Color.textMuted)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(closeShortcut)
                .accessibilityLabel(L.s("nearby_close"))
                .help(L.s("nearby_close"))
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 7)

            details
        }
        .background(Color.parchment)
    }

    private var details: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { authorAndVersion }
                    VStack(alignment: .leading, spacing: 3) { authorAndVersion }
                }
                .font(.system(size: 12))
                .foregroundStyle(Color.textMedium)

                Rectangle().fill(Color.stardewDivider).frame(height: 1)

                HStack(spacing: 6) {
                    Label(mod.isEnabled ? L.s("detail_enabled") : L.s("detail_disabled"),
                          systemImage: mod.isEnabled ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(mod.isEnabled ? Color.actionInk : Color.textMedium)
                    Spacer(minLength: 0)
                    ModTypeLabel(type: mod.modType)
                }

                if let update = appState.modUpdates[mod.id] {
                    Button {
                        if let nexusID = mod.nexusModID {
                            appState.openWebDownloadSheet(modId: nexusID, modName: mod.manifest.name)
                        } else if let value = update.updateURL, let url = URL(string: value) {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        Label(L.s("settings_update_to", update.newVersion), systemImage: "arrow.down.circle")
                    }
                    .buttonStyle(.link)
                    .tint(Color.actionInk)
                }

                if let description = mod.manifest.description, !description.isEmpty {
                    section("detail_description") {
                        Text(description)
                            .lineSpacing(1)
                            .textSelection(.enabled)
                    }
                }

                if let parent = mod.manifest.contentPackFor {
                    section("detail_content_pack_for") {
                        Label(parent.uniqueID, systemImage: "link")
                    }
                }

                if !mod.resolvedDependencies.isEmpty {
                    section("detail_dependencies") {
                        ForEach(Array(mod.resolvedDependencies.enumerated()), id: \.offset) { _, dependency in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Image(systemName: depIcon(dependency.status))
                                    .foregroundStyle(depColor(dependency.status))
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(dependency.modName ?? dependency.entry.uniqueID)
                                    if let issue = dependency.status.issueDescription {
                                        Text(issue).foregroundStyle(Color.textMedium)
                                    }
                                    if !dependency.entry.isRequired {
                                        Text(L.s("detail_optional")).foregroundStyle(Color.textMedium)
                                    }
                                }
                            }
                        }
                    }
                }

                section("detail_unique_id") {
                    Text(mod.manifest.uniqueID)
                        .font(.system(size: 12, design: .monospaced))
                        .textSelection(.enabled)
                }

                section("detail_folder") {
                    Text(mod.folderName)
                    Button(L.s("detail_show_in_finder")) {
                        NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: mod.folderURL.path(percentEncoded: false))
                    }
                    .buttonStyle(.link)
                    .tint(Color.actionInk)
                }

                if let nexusID = mod.nexusModID {
                    Button {
                        appState.openNexusModPage(modId: nexusID)
                    } label: {
                        Label(L.s("detail_view_on_nexus"), systemImage: "arrow.up.right.square")
                    }
                    .buttonStyle(.link)
                    .tint(Color.actionInk)
                }
            }
            .font(.system(size: 13))
            .foregroundStyle(Color.textDark)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    @ViewBuilder
    private var authorAndVersion: some View {
        Label(mod.manifest.author, systemImage: "person")
        Label("v\(mod.manifest.version)", systemImage: "tag")
            .monospacedDigit()
    }

    private func section(_ key: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L.s(key))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.textMedium)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func depIcon(_ status: DependencyStatus) -> String {
        switch status {
        case .satisfied: return "checkmark.circle.fill"
        case .missing: return "xmark.circle.fill"
        case .versionMismatch, .duplicate: return "exclamationmark.triangle.fill"
        case .disabled: return "pause.circle.fill"
        }
    }

    private func depColor(_ status: DependencyStatus) -> Color {
        switch status {
        case .satisfied: return .actionInk
        case .missing, .versionMismatch, .duplicate: return .stardewRed
        case .disabled: return .textMuted
        }
    }
}

struct ModTypeLabel: View {
    let type: ModType
    @Environment(AppState.self) private var appState

    var body: some View {
        let night = appState.settings.theme == .night
        let ink: Color
        let fill: Color
        switch type {
        case .codeMod:
            ink = night ? Color(hex: 0xDCCAF4) : Color.stardewPurpleDark
            fill = Color.stardewPurple.opacity(0.13)
        case .contentPack:
            ink = night ? Color(hex: 0xF3CD99) : Color(hex: 0x8A480C)
            fill = Color.stardewOrange.opacity(0.15)
        case .unknown:
            ink = Color.textMedium
            fill = Color.parchmentAlt
        }

        return Text(type.displayName)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(ink)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(fill, in: RoundedRectangle(cornerRadius: 4))
    }
}
