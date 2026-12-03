import SwiftUI

struct ModpackListView: View {
    @Environment(AppState.self) private var appState

    @State private var showCreateSheet = false
    @State private var showImportSheet = false
    @State private var showDeleteConfirmation = false
    @State private var modpackToDelete: Modpack?
    @State private var showCompareSheet = false
    @State private var showNearbyCompareSheet = false
    @State private var modpackSearchText = ""

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) {
                        profileActions
                        Spacer(minLength: 12)
                        profileSearch.frame(width: 176)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        profileActions
                        profileSearch
                    }
                }
                .padding(.bottom, 16)
                Divider().overlay(Color.stardewDivider)
                vanillaProfile
                ProfileSwitchPreview(plan: ModpackService.plan(for: [], mods: appState.mods))
                Divider().overlay(Color.stardewDivider)

                // Saved modpacks
                if appState.modpacks.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "archivebox")
                            .font(.system(size: 20))
                            .foregroundStyle(Color.textMuted.opacity(0.3))
                        Text(L.s("modpack_list_no_profiles"))
                            .font(.system(size: 12))
                            .foregroundStyle(Color.textMuted)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                } else {
                    let displayedModpacks = modpackSearchText.isEmpty
                        ? appState.modpacks
                        : appState.modpacks.filter {
                            $0.name.localizedCaseInsensitiveContains(modpackSearchText)
                        }
                    if displayedModpacks.isEmpty {
                        VStack(spacing: 8) {
                            Text(L.s("profiles_no_results"))
                                .foregroundStyle(Color.textMedium)
                            Button(L.s("clear_search")) { modpackSearchText = "" }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                    }
                    ForEach(displayedModpacks) { modpack in
                        ExpandableModpackCardView(
                            modpack: modpack,
                            isActive: appState.activeModpackID == modpack.id,
                            isExpanded: appState.expandedModpackID == modpack.id,
                            onApply: { applyModpack(modpack) },
                            onExportJSON: { showExportPanel(modpack: modpack, asZIP: false) },
                            onExportZIP: { showExportPanel(modpack: modpack, asZIP: true) },
                            onShareSMM: { showShareSMMPanel(modpack: modpack) },
                            onCopyClipboard: { appState.copyModpackToClipboard(modpack) },
                            onDelete: {
                                modpackToDelete = modpack
                                showDeleteConfirmation = true
                            }
                        )
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .scrollContentBackground(.hidden)
        .background(Color.parchment)
        .sheet(isPresented: $showCreateSheet) {
            ModpackCreateSheet()
                .environment(appState)
        }
        .sheet(isPresented: $showImportSheet) {
            ModpackImportSheet()
                .environment(appState)
        }
        .confirmationDialog(
            L.s("modpack_list_delete_confirm"),
            isPresented: $showDeleteConfirmation,
            presenting: modpackToDelete
        ) { modpack in
            Button(L.s("modpack_detail_delete_confirm", modpack.name), role: .destructive) {
                appState.deleteModpack(modpack)
            }
        } message: { modpack in
            Text(L.s("modpack_list_delete_message", modpack.name))
        }
        .onModDrop { urls in
            appState.importMods(from: urls)
        }
        .onChange(of: appState.expandedModpackID) { _, _ in
            appState.searchText = ""
            appState.filterMode = .all
        }
        .sheet(isPresented: $showCompareSheet) {
            CompareModpacksSheet()
                .environment(appState)
        }
        .sheet(isPresented: $showNearbyCompareSheet) {
            NearbyCompareSheet()
                .environment(appState)
        }
    }

    private var profileActions: some View {
        HStack(spacing: 10) {
            Button {
                showCreateSheet = true
            } label: {
                Label(L.s("modpack_create_title"), systemImage: "plus")
            }
            .buttonStyle(StardewPrimaryButtonStyle())

            Menu {
                Button(L.s("modpack_list_from_file")) { importFromFile() }
                Button(L.s("modpack_list_from_clipboard")) { appState.importModpackFromClipboard() }
                Divider()
                Button(L.s("modpack_list_from_url")) { showImportSheet = true }
                Button(L.s("modpack_list_from_nexus")) { showImportSheet = true }
            } label: {
                Label(L.s("common_import"), systemImage: "square.and.arrow.down")
            }
            .fixedSize()

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { compareActions }
                    .fixedSize()
                HStack(spacing: 10) { compareActions }
                    .labelStyle(.iconOnly)
                    .fixedSize()
            }
        }
        .buttonStyle(.borderless)
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(Color.textDark)
    }

    @ViewBuilder
    private var compareActions: some View {
        if appState.modpacks.count >= 2 {
            Button { showCompareSheet = true } label: {
                Label(L.s("modpack_list_compare"), systemImage: "arrow.left.arrow.right")
            }
            .help(L.s("modpack_list_compare"))
        }
        Button { showNearbyCompareSheet = true } label: {
            Label(L.s("modpack_list_nearby"), systemImage: "antenna.radiowaves.left.and.right")
        }
        .help(L.s("modpack_list_nearby"))
    }

    private var profileSearch: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").accessibilityHidden(true)
            TextField(L.s("modpack_search_profiles"), text: $modpackSearchText)
                .textFieldStyle(.plain)
                .foregroundStyle(Color.textDark)
            if !modpackSearchText.isEmpty {
                Button { modpackSearchText = "" } label: {
                    Label(L.s("clear_search"), systemImage: "xmark.circle.fill")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.plain)
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(Color.textMedium)
        .padding(.horizontal, 9)
        .frame(height: 28)
        .background(Color.parchmentAlt, in: RoundedRectangle(cornerRadius: 6))
        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.cardBorder, lineWidth: 1) }
    }

    private var vanillaProfile: some View {
        HStack(spacing: 12) {
            Image(systemName: "leaf")
                .foregroundStyle(Color.actionInk)
                .frame(width: 18)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(L.s("modpack_list_vanilla"))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.textDark)
                Text("\(L.s("modpack_builtin")) · \(L.s("modpack_list_zero_mods"))")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.textMedium)
            }
            Spacer()
            Button(L.s("modpack_load_profile"), action: applyVanilla)
                .buttonStyle(.bordered)
                .foregroundStyle(Color.actionInk)
                .disabled(appState.isImporting || appState.isModpackLoading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    // MARK: - Actions

    private func applyVanilla() {
        guard appState.hasGameFolderForAction() else { return }
        let result: ApplyResult
        do {
            result = try ModpackService.apply(ModpackService.plan(for: [], mods: appState.mods),
                                              settings: appState.settings)
        } catch {
            appState.errorMessage = error.localizedDescription
            return
        }
        DependencyResolver.resolveAll(mods: appState.mods)
        appState.activeModpackID = nil
        let failedCount = result.failures.count
        let count = result.disabled.count
        if failedCount > 0 {
            appState.showToast("Vanilla profile loaded but \(failedCount) mod\(failedCount == 1 ? "" : "s") failed to disable.", type: .warning)
        } else {
            appState.showToast("Vanilla profile loaded. \(count) mod\(count == 1 ? "" : "s") disabled.", type: .success)
        }
    }

    private func applyModpack(_ modpack: Modpack) {
        appState.applyModpack(modpack)
    }

    private func importFromFile() {
        let panel = NSOpenPanel()
        panel.title = L.s("modpack_import_title")
        panel.allowedContentTypes = [.json, .zip, .data]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false

        if panel.runModal() == .OK, let url = panel.url {
            appState.importModpackFromFile(url: url)
        }
    }

    private func showExportPanel(modpack: Modpack, asZIP: Bool) {
        let panel = NSSavePanel()
        panel.title = L.s("common_export")
        panel.nameFieldStringValue = "\(modpack.name).\(asZIP ? "zip" : "json")"

        if panel.runModal() == .OK, let url = panel.url {
            appState.exportModpack(modpack, asZIP: asZIP, to: url)
        }
    }

    private func showShareSMMPanel(modpack: Modpack) {
        let panel = NSSavePanel()
        panel.title = L.s("modpack_share")
        panel.nameFieldStringValue = "\(modpack.name).smm"

        if panel.runModal() == .OK, let url = panel.url {
            appState.shareModpackAsSMM(modpack, to: url)
        }
    }

}

// MARK: - Compare Modpacks Sheet

struct CompareModpacksSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var modpackA: Modpack?
    @State private var modpackB: Modpack?

    var body: some View {
        VStack(spacing: 16) {
            Text(L.s("compare_title"))
                .font(.stardew(size: 22))
                .foregroundStyle(Color.textDark)

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L.s("compare_profile_a"))
                        .font(.stardew(size: 14))
                        .foregroundStyle(Color.textMuted)
                    Picker("", selection: $modpackA) {
                        Text(L.s("compare_select")).tag(nil as Modpack?)
                        ForEach(appState.modpacks) { mp in
                            Text(mp.name).tag(mp as Modpack?)
                        }
                    }
                    .labelsHidden()
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(L.s("compare_profile_b"))
                        .font(.stardew(size: 14))
                        .foregroundStyle(Color.textMuted)
                    Picker("", selection: $modpackB) {
                        Text(L.s("compare_select")).tag(nil as Modpack?)
                        ForEach(appState.modpacks) { mp in
                            Text(mp.name).tag(mp as Modpack?)
                        }
                    }
                    .labelsHidden()
                }
            }

            if let modpackA, let modpackB {
                let a = appState.resolvedProfile(modpackA)
                let b = appState.resolvedProfile(modpackB)
                let enabledA = Set(a.entries.filter(\.isEnabled).map { $0.uniqueID.lowercased() })
                let enabledB = Set(b.entries.filter(\.isEnabled).map { $0.uniqueID.lowercased() })
                let inBoth = enabledA.intersection(enabledB)
                let onlyA = enabledA.subtracting(enabledB)
                let onlyB = enabledB.subtracting(enabledA)

                // Summary
                HStack(spacing: 20) {
                    Label(L.s("compare_shared", inBoth.count), systemImage: "checkmark.circle")
                        .foregroundStyle(Color.stardewGreen)
                    Label(L.s("compare_only_a", onlyA.count), systemImage: "a.circle")
                        .foregroundStyle(Color.stardewOrange)
                    Label(L.s("compare_only_b", onlyB.count), systemImage: "b.circle")
                        .foregroundStyle(Color.stardewBlue)
                }
                .font(.stardew(size: 14))

                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        if !inBoth.isEmpty {
                            sectionHeader(L.s("compare_in_both"), color: .stardewGreen)
                            ForEach(sortedNames(ids: inBoth, from: a, b), id: \.self) { name in
                                modRow(name, color: .stardewGreen)
                            }
                        }
                        if !onlyA.isEmpty {
                            sectionHeader(L.s("compare_only_in", a.name), color: .stardewOrange)
                            ForEach(sortedNames(ids: onlyA, from: a, b), id: \.self) { name in
                                modRow(name, color: .stardewOrange)
                            }
                        }
                        if !onlyB.isEmpty {
                            sectionHeader(L.s("compare_only_in", b.name), color: .stardewBlue)
                            ForEach(sortedNames(ids: onlyB, from: a, b), id: \.self) { name in
                                modRow(name, color: .stardewBlue)
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                }
            } else {
                Text(L.s("compare_select_hint"))
                    .font(.stardew(size: 14))
                    .foregroundStyle(Color.textMuted)
                    .frame(maxHeight: .infinity)
            }

            Button(L.s("common_done")) { dismiss() }
                .font(.stardew(size: 16))
                .buttonStyle(.plain)
                .foregroundStyle(Color.textMuted)
        }
        .padding(24)
        .frame(width: 520, height: 500)
        .background(Color.parchment)
    }

    private func sortedNames(ids: Set<String>, from a: Modpack, _ b: Modpack) -> [String] {
        let allEntries = a.entries + b.entries
        let nameMap = Dictionary(allEntries.map { ($0.uniqueID.lowercased(), $0.name) }, uniquingKeysWith: { first, _ in first })
        return ids.map { nameMap[$0] ?? $0 }.sorted()
    }

    @ViewBuilder
    private func sectionHeader(_ title: String, color: Color) -> some View {
        Text(title)
            .font(.stardew(size: 13))
            .foregroundStyle(color)
            .padding(.top, 8)
            .padding(.bottom, 2)
    }

    @ViewBuilder
    private func modRow(_ name: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(name)
                .font(.system(size: 12))
                .foregroundStyle(Color.textDark)
        }
        .padding(.vertical, 2)
    }
}
