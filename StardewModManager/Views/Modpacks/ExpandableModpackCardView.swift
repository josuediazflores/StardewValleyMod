import SwiftUI

struct ExpandableModpackCardView: View {
    @Environment(AppState.self) private var appState
    let modpack: Modpack
    let isActive: Bool
    let isExpanded: Bool
    let onApply: () -> Void
    let onExportJSON: () -> Void
    let onExportZIP: () -> Void
    let onShareSMM: () -> Void
    let onCopyClipboard: () -> Void
    let onDelete: () -> Void

    @State private var sortOrder = [KeyPathComparator(\Mod.manifest.name, order: .forward)]
    @State private var hoveredModID: String?
    @State private var isBatchMode = false
    @State private var selectedEntryIDs: Set<String> = []
    @State private var searchText = ""

    var body: some View {
        let plan = ModpackService.plan(for: modpack.entries, mods: appState.mods)
        VStack(alignment: .leading, spacing: 0) {
            cardHeader(entries: plan.entries)
            ProfileSwitchPreview(plan: plan)
                .background(isExpanded ? Color.parchmentAlt : Color.parchment)
            if isExpanded {
                entryControls
                if isBatchMode {
                    batchActionBar
                }
                savedModpackEntryList
            }
            Divider().overlay(Color.stardewDivider)
        }
        .onChange(of: isExpanded) { _, expanded in
            if !expanded { searchText = "" }
        }
    }

    private func cardHeader(entries: [ModpackEntry]) -> some View {
        let enabledCount = entries.filter(\.isEnabled).count
        let count = L.s("modpack_mods_count", entries.count)
        return HStack(spacing: 10) {
            Button {
                appState.expandedModpackID = isExpanded ? nil : modpack.id
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isExpanded ? Color.actionInk : Color.textMedium)
                        .frame(width: 10)
                        .accessibilityHidden(true)
                    ModpackEmblemView(emblem: modpack.emblem)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(modpack.name)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color.textDark)
                            .lineLimit(2)
                        HStack(spacing: 6) {
                            if isActive {
                                Label(L.s("modpack_active"), systemImage: "checkmark.circle.fill")
                                    .foregroundStyle(Color.actionInk)
                            }
                            Text(sourceLabel)
                            Text("·").accessibilityHidden(true)
                            if enabledCount == entries.count {
                                Text(count)
                            } else {
                                Text("\(enabledCount)/\(entries.count)")
                                    .accessibilityLabel("\(count), \(L.s("filter_enabled")) \(enabledCount)")
                            }
                        }
                        .font(.system(size: 12))
                        .foregroundStyle(Color.textMedium)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(L.s("modpack_load_profile"), action: onApply)
                .buttonStyle(.bordered)
                .foregroundStyle(Color.actionInk)
                .disabled(appState.isImporting || appState.isModpackLoading)

            Menu {
                Button(L.s("modpack_select")) {
                    appState.expandedModpackID = modpack.id
                    isBatchMode = true
                    selectedEntryIDs.removeAll()
                }
                Picker(L.s("modpack_emblem"), selection: Binding(
                    get: { modpack.emblem },
                    set: { appState.setModpackEmblem($0, for: modpack) }
                )) {
                    ForEach(ModpackEmblem.allCases, id: \.self) { option in
                        Label { Text(option.displayName) } icon: { option.image }
                            .tag(option)
                    }
                }
                .pickerStyle(.menu)
                Section(L.s("modpack_share")) {
                    Button(L.s("modpack_share_smm"), action: onShareSMM)
                    Button(L.s("modpack_copy_clipboard"), action: onCopyClipboard)
                }
                Section(L.s("common_export")) {
                    Button(L.s("modpack_export_json"), action: onExportJSON)
                    Button(L.s("modpack_export_zip"), action: onExportZIP)
                }
                Divider()
                Button(L.s("modpack_detail_delete"), role: .destructive, action: onDelete)
            } label: {
                Label(modpack.name, systemImage: "ellipsis.circle")
                    .labelStyle(.iconOnly)
                    .font(.system(size: 17))
                    .foregroundStyle(Color.textMedium)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(isExpanded ? Color.parchmentAlt : Color.parchment)
    }

    private var entryControls: some View {
        @Bindable var state = appState
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                StardewSegmentedPicker(selection: $state.filterMode, label: { $0.shortLabel })
                    .fixedSize()
                Spacer(minLength: 0)
                entrySearch.frame(width: 168)
            }
            HStack(spacing: 12) {
                Picker(L.s("menu_show_all"), selection: $state.filterMode) {
                    ForEach(ModFilter.allCases) { filter in
                        Text(filter.displayName).tag(filter)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize()
                Spacer(minLength: 0)
                entrySearch.frame(minWidth: 90, maxWidth: 200)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var entrySearch: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").accessibilityHidden(true)
            TextField(L.s("modpack_search_mods"), text: $searchText)
                .textFieldStyle(.plain)
                .foregroundStyle(Color.textDark)
            if !searchText.isEmpty {
                Button { searchText = "" } label: {
                    Label(L.s("clear_search"), systemImage: "xmark.circle.fill")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.plain)
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(Color.textMedium)
        .padding(.horizontal, 8)
        .frame(height: 27)
        .background(Color.parchmentAlt, in: RoundedRectangle(cornerRadius: 5))
        .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(Color.cardBorder, lineWidth: 1) }
    }

    // MARK: - Saved Modpack Entry List

    @ViewBuilder
    private var savedModpackEntryList: some View {
        let allEntries = appState.filteredEntriesForModpack(modpack)
        let entries = searchText.isEmpty ? allEntries : allEntries.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
        }
        let installedIDs = Set(appState.mods.map { $0.id.lowercased() })

        if entries.isEmpty {
            let hasEntries = !modpack.entries.isEmpty || !appState.mods.isEmpty
            let isSearching = !searchText.isEmpty || !appState.searchText.isEmpty
            VStack(spacing: 8) {
                if hasEntries {
                    Text(isSearching ? L.s("installed_no_results") : appState.filterMode.emptyMessage)
                    Button(L.s("menu_show_all")) {
                        searchText = ""
                        appState.searchText = ""
                        appState.filterMode = .all
                    }
                } else {
                    Text(L.s("modpack_no_mods"))
                }
            }
            .foregroundStyle(Color.textMedium)
            .frame(maxWidth: .infinity, minHeight: 100)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(entries.enumerated()), id: \.element.uniqueID) { index, entry in
                        let isInstalled = installedIDs.contains(entry.uniqueID.lowercased())

                        HStack(spacing: 8) {
                            if isBatchMode {
                                Image(systemName: selectedEntryIDs.contains(entry.uniqueID) ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 14))
                                    .foregroundStyle(selectedEntryIDs.contains(entry.uniqueID) ? Color.actionInk : Color.textMuted)
                            }

                            StardewIcon(type: .gear, size: 14)
                                .opacity(isInstalled ? 1 : 0.3)
                                .accessibilityHidden(true)

                            // Dense list text reads better in the system font than in
                            // the VT323 pixel font; versions use a monospaced face.
                            Text(entry.name)
                                .font(.system(size: 13))
                                .foregroundStyle(isInstalled ? Color.textDark : Color.textMuted)
                                .lineLimit(1)

                            if let version = entry.version {
                                Text(version)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(Color.textLight)
                            }

                            Spacer()

                            if !isInstalled {
                                Text(L.s("modpack_missing"))
                                    .font(.stardew(size: 12))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.stardewRed.opacity(0.15))
                                    .foregroundStyle(Color.stardewRed)
                                    .clipShape(Capsule())
                            } else {
                                Toggle("", isOn: Binding(
                                    get: { entry.isEnabled },
                                    set: { _ in
                                        appState.toggleModpackEntry(modpackID: modpack.id, entryID: entry.uniqueID)
                                    }
                                ))
                                .toggleStyle(StardewToggleStyle())
                                .labelsHidden()
                                .accessibilityLabel(entry.name)
                                .accessibilityValue(entry.isEnabled ? L.s("detail_enabled") : L.s("detail_disabled"))
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if isBatchMode {
                                if selectedEntryIDs.contains(entry.uniqueID) {
                                    selectedEntryIDs.remove(entry.uniqueID)
                                } else {
                                    selectedEntryIDs.insert(entry.uniqueID)
                                }
                            }
                        }
                        .contextMenu {
                            Button(entry.isEnabled ? L.s("modpack_disable") : L.s("modpack_enable")) {
                                appState.toggleModpackEntry(modpackID: modpack.id, entryID: entry.uniqueID)
                            }
                            Divider()
                            Button(L.s("modpack_remove"), role: .destructive) {
                                appState.removeModpackEntry(modpackID: modpack.id, entryID: entry.uniqueID)
                            }
                        }

                        if index < entries.count - 1 {
                            Divider().overlay(Color.stardewDivider)
                                .padding(.leading, 36)
                        }
                    }
                }
            }
            .frame(height: min(CGFloat(entries.count) * 38, 500))
            .background(Color.parchment)
        }
    }

    // MARK: - Batch Action Bar

    private var batchActionBar: some View {
        let allIDs = Set(appState.filteredEntriesForModpack(modpack).filter {
            searchText.isEmpty || $0.name.localizedCaseInsensitiveContains(searchText)
        }.map(\.uniqueID))
        let count = L.s("modpack_selected_count", selectedEntryIDs.count)
        return HStack(spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    Text(count)
                        .foregroundStyle(Color.textDark)
                    batchCommands(allIDs: allIDs)
                }
                .fixedSize()
                Menu(count) {
                    batchCommands(allIDs: allIDs)
                }
                .fixedSize()
            }
            Spacer(minLength: 0)
            Button(L.s("common_cancel"), action: finishBatch)
        }
        .buttonStyle(.borderless)
        .tint(Color.actionInk)
        .font(.system(size: 12, weight: .medium))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.parchmentAlt)
    }

    @ViewBuilder
    private func batchCommands(allIDs: Set<String>) -> some View {
        Button(selectedEntryIDs == allIDs ? L.s("modpack_deselect_all") : L.s("modpack_select_all")) {
            selectedEntryIDs = selectedEntryIDs == allIDs ? [] : allIDs
        }
        .disabled(allIDs.isEmpty)
        Button(L.s("modpack_enable_all")) {
            appState.batchToggleModpackEntries(modpackID: modpack.id, entryIDs: selectedEntryIDs, enabled: true)
            finishBatch()
        }
        .disabled(selectedEntryIDs.isEmpty)
        Button(L.s("modpack_disable_all")) {
            appState.batchToggleModpackEntries(modpackID: modpack.id, entryIDs: selectedEntryIDs, enabled: false)
            finishBatch()
        }
        .disabled(selectedEntryIDs.isEmpty)
        Button(L.s("modpack_remove_selected"), role: .destructive) {
            appState.batchRemoveModpackEntries(modpackID: modpack.id, entryIDs: selectedEntryIDs)
            finishBatch()
        }
        .disabled(selectedEntryIDs.isEmpty)
    }

    private func finishBatch() {
        isBatchMode = false
        selectedEntryIDs.removeAll()
    }

    // MARK: - Helpers

    private func toggleMod(_ mod: Mod) {
        if mod.isEnabled {
            appState.performDisableMod(mod)
        } else {
            appState.performEnableMod(mod)
        }
    }

    private var sourceLabel: String {
        switch modpack.source {
        case .manual: L.s("modpack_manual")
        case .nexusCollection: L.s("modpack_nexus_collection")
        case .imported: L.s("modpack_imported")
        case .externalURL: L.s("modpack_external")
        case .currentProfile: L.s("modpack_live")
        }
    }

}

// MARK: - Shared Cell Views

struct ModNameCell: View {
    let mod: Mod

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(mod.modType == .codeMod ? Color.stardewPurple : Color.stardewOrange)
                .frame(width: 8, height: 8)

            Text(mod.manifest.name)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.textDark)
                .lineLimit(1)

            if mod.isBuiltIn {
                Text(L.s("row_built_in"))
                    .font(.system(size: 10, weight: .medium))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Color.stardewBlue.opacity(0.15))
                    .foregroundStyle(Color.stardewBlue)
                    .clipShape(Capsule())
            }
        }
        .opacity(mod.isEnabled ? 1 : 0.5)
    }
}

struct ModTypeBadge: View {
    let mod: Mod

    var body: some View {
        let color: Color = mod.modType == .codeMod ? .stardewPurple : .stardewOrange
        Text(mod.modType.displayName)
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.1))
            .foregroundStyle(color)
            .clipShape(Capsule())
            .opacity(mod.isEnabled ? 1 : 0.5)
    }
}

private struct VersionCell: View {
    let mod: Mod
    let updateInfo: ModUpdateInfo?

    var body: some View {
        HStack(spacing: 4) {
            Text(mod.manifest.version)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(Color.textMuted)
                .opacity(mod.isEnabled ? 1 : 0.5)

            if let update = updateInfo {
                Button {
                    if let urlString = update.updateURL, let url = URL(string: urlString) {
                        NSWorkspace.shared.open(url)
                    }
                } label: {
                    HStack(spacing: 2) {
                        Image(systemName: "arrow.up.circle.fill")
                        Text(update.newVersion)
                    }
                    .font(.system(size: 10))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Color.stardewBlue.opacity(0.12))
                    .foregroundStyle(Color.stardewBlue)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(L.s("row_update_help"))
            }
        }
    }
}
