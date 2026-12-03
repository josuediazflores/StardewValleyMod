import SwiftUI

struct WorkspaceHeading: View {
    @Environment(AppState.self) private var appState
    let section: SidebarItem

    init(_ section: SidebarItem) {
        self.section = section
    }

    var body: some View {
        HStack(spacing: 12) {
            SidebarToggleButton()
                .labelStyle(.iconOnly)
                .buttonStyle(.bordered)
                .foregroundStyle(Color.textMedium)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(section == .browseNexus ? "Nexus Mods" : section.displayName)
                    .font(.stardew(size: 38))
                    .foregroundStyle(Color.textDark)
                    .accessibilityAddTraits(.isHeader)
                    .layoutPriority(1)
                if let summary {
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(Color.textMuted)
                }
            }
            if section == .installedMods, let profile = appState.activeModpack {
                Spacer(minLength: 0)
                HStack(spacing: 7) {
                    ModpackEmblemView(emblem: profile.emblem)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(L.s("nxm_current_profile"))
                            .font(.caption)
                            .foregroundStyle(Color.textMuted)
                        Text(profile.name)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color.textDark)
                            .lineLimit(1)
                    }
                }
                .accessibilityElement(children: .combine)
                .help(profile.name)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 5)
        .background(Color.parchment)
    }

    private var summary: String? {
        switch section {
        case .installedMods: L.s("workspace_installed_count", appState.mods.count)
        case .modpacks: L.s("modpack_list_status", appState.modpacks.count, appState.mods.count)
        case .browseNexus: nil
        }
    }
}

struct SidebarToggleButton: View {
    @AppStorage(DefaultsKey.sidebarHidden) private var sidebarHidden = false

    var body: some View {
        let title = L.s(sidebarHidden ? "sidebar_show" : "sidebar_hide")
        Button(title, systemImage: "sidebar.left") {
            sidebarHidden.toggle()
        }
        .help(title)
    }
}
