import SwiftUI
import UniformTypeIdentifiers

struct InstalledModsView: View {
    @Environment(AppState.self) private var appState
    @AppStorage(DefaultsKey.compactModRows) private var compactRows = false
    @State private var isBatchMode = false
    @State private var selectedFolders: Set<URL> = []
    @State private var showBatchDeleteConfirmation = false
    @State private var isDropTargeted = false
    @State private var showNexusURLSheet = false
    @State private var nexusURLInput = ""
    @State private var isDownloadingFromURL = false
    @FocusState private var isListFocused: Bool
    @State private var hasClaimedInitialFocus = false

    @State private var showCompactInspector = false

    var body: some View {
        GeometryReader { geometry in
            // Width available after the sidebar. Keep enough room for a useful mod list.
            let compact = geometry.size.width < 780
            HSplitView {
                libraryPane(compact: compact)
                if !compact, !isBatchMode, let mod = appState.selectedMod {
                    ModDetailView(mod: mod) { appState.selectedModFolder = nil }
                        .frame(minWidth: 250, idealWidth: 300, maxWidth: 400)
                }
            }
            .onChange(of: compact) { _, isCompact in
                if !isCompact { showCompactInspector = false }
            }
        }
        .sheet(isPresented: $showCompactInspector) {
            if let mod = appState.selectedMod {
                ModDetailView(mod: mod, closeShortcut: .cancelAction) { showCompactInspector = false }
                    .frame(width: 360, height: 360)
            }
        }
        .onChange(of: appState.selectedMod?.installationFolder) { _, folder in
            if folder == nil { showCompactInspector = false }
        }
    }

    private func libraryPane(compact: Bool) -> some View {
        @Bindable var state = appState
        let mods = appState.filteredMods
        let selectedMods = appState.editableMods(at: selectedFolders)
        return VStack(spacing: 0) {
            WorkspaceHeading(.installedMods)
            HStack(spacing: 12) {
                ViewThatFits(in: .horizontal) {
                    StardewSegmentedPicker(selection: $state.filterMode, label: { $0.shortLabel })
                        .fixedSize()
                    Picker(L.s("installed_filter"), selection: $state.filterMode) {
                        ForEach(ModFilter.allCases) { filter in
                            Text(filter.displayName).tag(filter)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }

                Spacer()

                HStack(spacing: 4) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.textMuted)
                    TextField(L.s("installed_search"), text: $state.searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.textDark)
                        .frame(minWidth: 72)
                    if !appState.searchText.isEmpty {
                        Button {
                            appState.searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(Color.textMuted)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L.s("clear_search"))
                    }
                }
                .padding(.horizontal, 8)
                .frame(maxWidth: 156, minHeight: 26)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.parchment)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(Color.cardBorder, lineWidth: 1)
                        )
                )
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.parchment)

            if isBatchMode {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        selectionSummary(count: selectedMods.count, mods: mods)
                        Spacer(minLength: 0)
                        batchActions(count: selectedMods.count)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack { selectionSummary(count: selectedMods.count, mods: mods) }
                        HStack { batchActions(count: selectedMods.count) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            } else {
                ViewThatFits(in: .horizontal) {
                    actionBar(compact: compact, iconsOnly: false)
                    actionBar(compact: compact, iconsOnly: true)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }

            Rectangle().fill(Color.stardewDivider).frame(height: 1).padding(.horizontal, 16)

            if mods.isEmpty {
                if !appState.settings.isGamePathValid {
                    VStack(spacing: 12) {
                        Text(L.s("library_requires_game_folder"))
                            .foregroundStyle(Color.textMedium)
                            .multilineTextAlignment(.center)
                        Button(L.s("library_choose_game_folder"), action: appState.chooseGameFolder)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if appState.mods.isEmpty {
                    VStack(spacing: 16) {
                        StardewIcon(type: .arrowBox, size: 48)

                        Text(L.s("installed_no_mods"))
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Color.textDark)

                        Text(L.s("installed_no_mods_hint"))
                            .font(.system(size: 13))
                            .foregroundStyle(Color.textMuted)
                            .multilineTextAlignment(.center)

                        HStack(spacing: 12) {
                            Button { openFilePicker() } label: {
                                Text(L.s("installed_choose_files"))
                                    .font(.stardew(size: 16))
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(Color.stardewGreenDark)
                                    .foregroundStyle(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                            }
                            .buttonStyle(.plain)

                            Button { openFolderPicker() } label: {
                                Text(L.s("installed_choose_folder"))
                                    .font(.stardew(size: 16))
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(Color.accentGold)
                                    .foregroundStyle(Color.textDark)
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "tray")
                            .font(.system(size: 28))
                            .foregroundStyle(Color.textMuted.opacity(0.3))
                        Text(appState.searchText.isEmpty ? appState.filterMode.emptyMessage : L.s("installed_no_results"))
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Color.textDark)
                        Button(L.s("menu_show_all")) {
                            appState.filterMode = .all
                            appState.searchText = ""
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0, pinnedViews: []) {
                            ForEach(Array(mods.enumerated()), id: \.element.installationFolder) { index, mod in
                                VStack(spacing: 0) {
                                    InstalledModRow(
                                        mod: mod,
                                        compactRows: compactRows,
                                        isBatchMode: isBatchMode,
                                        isSelected: selectedFolders.contains(mod.installationFolder),
                                        onToggleSelection: { toggleSelection(mod) }
                                    )

                                    if index < mods.count - 1 {
                                        Color.stardewDivider.frame(height: 1)
                                            .padding(.horizontal, 16)
                                    }
                                }
                                .id(mod.installationFolder)
                            }
                        }
                    }
                    .focusable()
                    .focused($isListFocused)
                    .focusEffectDisabled()
                    .onKeyPress { keyPress in
                        handleKeyPress(keyPress, proxy: proxy)
                    }
                    .onAppear {
                        // Claim focus only on the list's genuine first appearance, never when it
                        // reappears because a search query started matching again mid-typing.
                        guard !hasClaimedInitialFocus, appState.searchText.isEmpty else { return }
                        hasClaimedInitialFocus = true
                        isListFocused = true
                    }
                }
            }
        }
        .frame(minWidth: compact ? 0 : 490)
        .background(Color.parchment)
        .overlay(
            Rectangle()
                .strokeBorder(Color.stardewGreen, lineWidth: 3)
                .opacity(isDropTargeted ? 1 : 0)
        )
        .onModDrop(isTargeted: $isDropTargeted) { urls in
            appState.importMods(from: urls)
        }
        .onChange(of: Set(mods.map(\.installationFolder)), initial: true) { _, visibleFolders in
            selectedFolders.formIntersection(visibleFolders)
            if let folder = appState.selectedModFolder, !visibleFolders.contains(folder) {
                appState.selectedModFolder = nil
            }
        }
        .confirmationDialog(
            L.s("installed_delete_title", selectedMods.count),
            isPresented: $showBatchDeleteConfirmation
        ) {
            Button(L.s("installed_delete_title", selectedMods.count), role: .destructive) {
                appState.softDeleteMods(selectedMods)
                selectedFolders.removeAll()
                isBatchMode = false
            }
        } message: {
            let names = selectedMods.map { $0.manifest.name }.joined(separator: ", ")
            Text(L.s("installed_delete_confirm") + "\n\n\(names)")
        }

        .sheet(isPresented: $showNexusURLSheet) {
            VStack(spacing: 16) {
                Text(L.s("installed_nexus_sheet_title"))
                    .font(.stardew(size: 22))
                    .foregroundStyle(Color.textDark)

                Text(L.s("installed_nexus_sheet_desc"))
                    .font(.system(size: 12))
                    .foregroundStyle(Color.textMuted)

                TextField(L.s("installed_nexus_placeholder"), text: $nexusURLInput)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13))

                HStack(spacing: 12) {
                    Button(L.s("common_cancel")) {
                        showNexusURLSheet = false
                    }
                    .font(.stardew(size: 16))
                    .foregroundStyle(Color.textMuted)
                    .buttonStyle(.plain)

                    Button {
                        isDownloadingFromURL = true
                        showNexusURLSheet = false
                        appState.importFromNexusURL(nexusURLInput)
                        isDownloadingFromURL = false
                    } label: {
                        if isDownloadingFromURL {
                            ProgressView()
                                .scaleEffect(0.7)
                        } else {
                            Text(L.s("installed_nexus_install"))
                                .font(.stardew(size: 16))
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(nexusURLInput.isEmpty ? Color.stardewGreen.opacity(0.4) : Color.stardewGreen)
                    )
                    .buttonStyle(.plain)
                    .disabled(nexusURLInput.isEmpty)
                }
            }
            .padding(24)
            .frame(width: 460)
            .background(Color.parchment)
        }
        .onChange(of: appState.showImportPicker) { _, newValue in
            if newValue {
                appState.showImportPicker = false
                openFilePicker()
            }
        }
    }

    @ViewBuilder
    private func selectionSummary(count: Int, mods: [Mod]) -> some View {
        let selectable = Set(mods.filter { !$0.isBuiltIn }.map(\.installationFolder))
        let allSelected = !selectable.isEmpty && selectedFolders == selectable
        Text(L.s("installed_selected_count", count))
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Color.textDark)
        Button(allSelected ? L.s("installed_deselect_all") : L.s("installed_select_all")) {
            selectedFolders = allSelected ? [] : selectable
        }
        .buttonStyle(.borderless)
        .foregroundStyle(Color.actionInk)
    }

    @ViewBuilder
    private func batchActions(count: Int) -> some View {
        Group {
            Button(L.s("installed_enable")) {
                appState.batchEnableMods(selectedFolders)
                finishBatchSelection()
            }
            Button(L.s("installed_disable")) {
                appState.batchDisableMods(selectedFolders)
                finishBatchSelection()
            }
            Button(L.s("common_delete"), role: .destructive) {
                showBatchDeleteConfirmation = true
            }
        }
        .disabled(count == 0)
        Button(L.s("common_cancel"), action: finishBatchSelection)
    }

    private func finishBatchSelection() {
        selectedFolders.removeAll()
        isBatchMode = false
    }

    private func actionBar(compact: Bool, iconsOnly: Bool) -> some View {
        HStack(spacing: 12) {
            Menu {
                Button(L.s("installed_choose_files"), action: openFilePicker)
                Button(L.s("installed_add_folder"), action: openFolderPicker)
                Button(L.s("installed_nexus_url")) {
                    guard appState.hasGameFolderForAction() else { return }
                    nexusURLInput = ""
                    showNexusURLSheet = true
                }
                Button(L.s("installed_import_stardrop"), action: importFromStardrop)
            } label: {
                Label(L.s("installed_import"), systemImage: "square.and.arrow.down")
            } primaryAction: {
                openFilePicker()
            }
            .fixedSize()
            .tint(Color.actionInk)

            Spacer()

            if compact, appState.selectedMod != nil {
                Button { showCompactInspector = true } label: {
                    Image(systemName: "sidebar.right")
                }
                .accessibilityLabel(L.s("installed_show_details"))
                .help(L.s("installed_show_details"))
            }

            if !appState.modUpdates.isEmpty {
                // Tappable pill that activates the existing Updates filter.
                Button {
                    appState.filterMode = .updates
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 11))
                        if !iconsOnly {
                            Text(L.s("installed_update_count", appState.modUpdates.count))
                                .font(.system(size: 13, weight: .medium))
                        }
                    }
                    .foregroundStyle(Color.stardewBlueText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule().fill(Color.stardewBlueText.opacity(0.12))
                    )
                }
                .buttonStyle(.plain)
                .help(L.s("installed_update_filter_help"))
                .accessibilityLabel(L.s("installed_update_count", appState.modUpdates.count))
                .accessibilityHint(L.s("installed_update_filter_help"))
            } else if appState.isCheckingUpdates {
                HStack(spacing: 4) {
                    ProgressView()
                        .scaleEffect(0.5)
                        .frame(width: 12, height: 12)
                    if !iconsOnly {
                        Text(L.s("installed_checking"))
                            .font(.system(size: 12))
                    }
                }
                .foregroundStyle(Color.textMuted)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L.s("installed_checking"))
            }

            Menu {
                Picker(L.s("installed_row_spacing"), selection: $compactRows) {
                    Text(L.s("installed_rows_comfortable")).tag(false)
                    Text(L.s("installed_rows_compact")).tag(true)
                }
                .pickerStyle(.inline)
            } label: {
                if iconsOnly {
                    Image(systemName: "list.bullet")
                } else {
                    Label(L.s("installed_row_spacing"), systemImage: "list.bullet")
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .foregroundStyle(Color.textDark)
            .help(L.s("installed_row_spacing"))
            .accessibilityLabel(L.s("installed_row_spacing"))
            .accessibilityValue(L.s(compactRows ? "installed_rows_compact" : "installed_rows_comfortable"))

            Button {
                appState.sortOption = appState.sortOption == .name ? .dateAdded : .name
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: appState.sortOption == .name ? "textformat.abc" : "calendar.badge.clock")
                        .font(.system(size: 12))
                    if !iconsOnly { Text(appState.sortOption.displayName) }
                }
                .foregroundStyle(Color.textDark)
            }
            .buttonStyle(.borderless)
            .help(L.s("sort_help"))
            .accessibilityLabel(L.s("sort_help"))
            .accessibilityValue(appState.sortOption.displayName)

            Button {
                isBatchMode = true
                selectedFolders.removeAll()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 14))
                    if !iconsOnly { Text(L.s("installed_select")) }
                }
                .foregroundStyle(Color.textDark)
            }
            .buttonStyle(.borderless)
            .help(L.s("installed_select_help"))
            .accessibilityLabel(L.s("installed_select_help"))
        }
        .lineLimit(1)
    }

    private func toggleSelection(_ mod: Mod) {
        if selectedFolders.contains(mod.installationFolder) {
            selectedFolders.remove(mod.installationFolder)
        } else {
            selectedFolders.insert(mod.installationFolder)
        }
    }

    private func toggleMod(_ mod: Mod) {
        if mod.isEnabled {
            appState.performDisableMod(mod)
        } else {
            appState.performEnableMod(mod)
        }
    }

    // MARK: - Import

    private func openFilePicker() {
        guard appState.hasGameFolderForAction() else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.zip]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.title = "Select Mod ZIP Files"

        if panel.runModal() == .OK {
            appState.importMods(from: panel.urls)
        }
    }

    private func openFolderPicker() {
        guard appState.hasGameFolderForAction() else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.title = "Select Mod Folders"

        if panel.runModal() == .OK {
            appState.importMods(from: panel.urls)
        }
    }

    private func importFromStardrop() {
        guard appState.hasGameFolderForAction() else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = L.s("stardrop_picker_message")
        panel.directoryURL = detectStardropModsFolder() ?? FileManager.default.homeDirectoryForCurrentUser

        if panel.runModal() == .OK, let url = panel.urls.first {
            appState.importMods(from: [url])
        }
    }

    /// Stardrop (the cross-platform mod manager) keeps the active profile's mods in
    /// "<app data>/Stardrop/Data/Selected Mods"; the app-data root depends on the
    /// .NET runtime version it was built with.
    private func detectStardropModsFolder() -> URL? {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let dataDirs = [
            home.appending(path: "Library/Application Support/Stardrop/Data"),
            home.appending(path: ".config/Stardrop/Data"),
            home.appending(path: ".local/share/Stardrop/Data"),
        ]
        for dir in dataDirs {
            let selected = dir.appending(path: "Selected Mods")
            if fm.fileExists(atPath: selected.path(percentEncoded: false)) { return selected }
            if fm.fileExists(atPath: dir.path(percentEncoded: false)) { return dir }
        }
        return nil
    }

    // MARK: - Keyboard Navigation

    private func handleKeyPress(_ keyPress: KeyPress, proxy: ScrollViewProxy) -> KeyPress.Result {
        let shift = keyPress.modifiers.contains(.shift)
        let cmd = keyPress.modifiers.contains(.command)

        switch keyPress.key {
        case .upArrow:
            moveSelection(by: -1, extending: shift, proxy: proxy)
            return .handled
        case .downArrow:
            moveSelection(by: 1, extending: shift, proxy: proxy)
            return .handled
        case .space, .return:
            toggleSelectedMods()
            return .handled
        case .delete:
            deleteSelectedMods()
            return .handled
        case .escape:
            if isBatchMode {
                isBatchMode = false
                selectedFolders.removeAll()
            } else {
                appState.selectedModFolder = nil
            }
            return .handled
        default:
            if cmd && keyPress.characters == "a" {
                isBatchMode = true
                selectedFolders = Set(appState.filteredMods.filter { !$0.isBuiltIn }.map(\.installationFolder))
                return .handled
            }
            return .ignored
        }
    }

    private func moveSelection(by step: Int, extending: Bool, proxy: ScrollViewProxy) {
        let mods = appState.filteredMods
        guard !mods.isEmpty else { return }
        let current = mods.firstIndex { $0.installationFolder == appState.selectedModFolder }
        let first = step > 0 ? 0 : mods.count - 1
        let index: Int
        if extending {
            let start = current ?? first
            if !isBatchMode {
                isBatchMode = true
                selectedFolders = mods[start].isBuiltIn ? [] : [mods[start].installationFolder]
            }
            index = min(max(start + step, 0), mods.count - 1)
            if !mods[index].isBuiltIn { selectedFolders.insert(mods[index].installationFolder) }
        } else if let current, mods.indices.contains(current + step) {
            index = current + step
        } else {
            index = first
        }
        let folder = mods[index].installationFolder
        appState.selectedModFolder = folder
        withAnimation { proxy.scrollTo(folder, anchor: .center) }
    }

    private func toggleSelectedMods() {
        if isBatchMode {
            let modsToToggle = appState.editableMods(at: selectedFolders)
            guard !modsToToggle.isEmpty else { return }
            let hasEnabled = modsToToggle.contains { $0.isEnabled }
            if hasEnabled {
                appState.batchDisableMods(selectedFolders)
            } else {
                appState.batchEnableMods(selectedFolders)
            }
        } else if let mod = appState.selectedMod, !mod.isBuiltIn {
            toggleMod(mod)
        }
    }

    private func deleteSelectedMods() {
        if isBatchMode {
            showBatchDeleteConfirmation = !appState.editableMods(at: selectedFolders).isEmpty
        } else if let mod = appState.selectedMod, !mod.isBuiltIn {
            appState.softDeleteMods([mod])
        }
    }
}

// MARK: - Installed Mod Row

/// One row of the installed-mods list. Owns its own hover state so pointer moves
/// invalidate only this row, not the whole list (which would recompute the O(n log n)
/// `filteredMods` on every pointer move).
private struct InstalledModRow: View {
    @Environment(AppState.self) private var appState
    let mod: Mod
    let compactRows: Bool
    let isBatchMode: Bool
    let isSelected: Bool
    let onToggleSelection: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 0) {
            // Checkbox in delete mode
            if isBatchMode {
                if mod.isBuiltIn {
                    // Empty space to keep alignment
                    Color.clear.frame(width: 24, height: 24)
                        .padding(.trailing, 8)
                } else {
                    Button {
                        onToggleSelection()
                    } label: {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 18))
                            .foregroundStyle(isSelected ? Color.actionInk : Color.textMuted)
                    }
                    .buttonStyle(.borderless)
                    .padding(.trailing, 8)
                    .accessibilityLabel(mod.manifest.name)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }

            // Left: mod info
            HStack(spacing: 10) {
                // Enable/disable dot (secondary indicator; the trailing Toggle is the
                // primary control and carries the accessible state).
                Circle()
                    .fill(mod.isEnabled ? Color.stardewGreen : Color.stardewRed.opacity(0.72))
                    .frame(width: 9, height: 9)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(mod.manifest.name)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.textDark)
                            .lineLimit(1)
                            .layoutPriority(1)
                            .help(mod.manifest.name)
                            .accessibilityLabel(compactRows ? compactModLabel : mod.manifest.name)
                            .accessibilityAddTraits(appState.selectedModFolder == mod.installationFolder && !isBatchMode ? .isSelected : [])

                        if !compactRows, let folder = mod.subfolder {
                            Text(folder)
                                .font(.system(size: 11))
                                .lineLimit(1)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.parchmentAlt, in: RoundedRectangle(cornerRadius: 4))
                                .foregroundStyle(Color.textMedium)
                                .help(folder)
                        }

                        if mod.isBuiltIn {
                            Text(L.s("row_built_in"))
                                .font(.caption2)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.parchmentAlt, in: RoundedRectangle(cornerRadius: 4))
                                .foregroundStyle(Color.textMedium)
                        }

                        if mod.resolvedDependencies.contains(where: \.blocksLoading) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(Color.stardewOrange)
                                .help(L.s("row_missing_deps"))
                                .accessibilityLabel(L.s("row_missing_deps"))
                        }
                    }

                    if !compactRows {
                        Text(mod.manifest.author)
                            .font(.system(size: 12))
                            .foregroundStyle(Color.textMedium)
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 12)

            // Right: version + update badge + type badge
            VStack(alignment: .trailing, spacing: 3) {
                HStack(spacing: 6) {
                    Text("v\(mod.manifest.version)")
                        .font(.system(size: 12))
                        .monospacedDigit()
                        .foregroundStyle(Color.textDark)
                        .lineLimit(1)

                    if let update = appState.modUpdates[mod.id] {
                        Button {
                            if let urlString = update.updateURL, let url = URL(string: urlString) {
                                NSWorkspace.shared.open(url)
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "arrow.up.circle.fill")
                                Text(update.newVersion)
                            }
                            .font(.system(size: 10, weight: .medium))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.stardewBlue.opacity(0.15))
                            .foregroundStyle(Color.stardewBlueText)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .help(L.s("row_update_help"))
                        .accessibilityLabel(L.s("row_update_help"))
                        .accessibilityValue(update.newVersion)
                    }
                }

                if !compactRows {
                    ModTypeLabel(type: mod.modType)
                }
            }

            // Enable/disable toggle (primary control). Hidden in batch mode and for
            // built-in SMAPI components, which cannot be toggled.
            if !isBatchMode && !mod.isBuiltIn {
                Toggle("", isOn: Binding(
                    get: { mod.isEnabled },
                    set: { _ in toggleMod(mod) }
                ))
                .toggleStyle(StardewToggleStyle())
                .labelsHidden()
                .padding(.leading, 22)
                .accessibilityLabel(mod.manifest.name)
                .accessibilityValue(mod.isEnabled ? L.s("detail_enabled") : L.s("detail_disabled"))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, compactRows ? 4 : 9)
        .opacity(isBatchMode && mod.isBuiltIn ? 0.75 : 1.0)
        .background(
            isBatchMode && isSelected
                ? Color.rowSelected
                : appState.selectedModFolder == mod.installationFolder && !isBatchMode
                    ? Color.rowSelected
                    : isHovered
                        ? Color.rowHover
                        : Color.clear
        )
        .contentShape(Rectangle())
        .onTapGesture {
            if isBatchMode {
                if !mod.isBuiltIn {
                    onToggleSelection()
                }
            } else {
                appState.selectedModFolder = mod.installationFolder
            }
        }
        .onHover { hovering in
            isHovered = hovering
        }
        .contextMenu {
            if !isBatchMode {
                if !mod.isBuiltIn {
                    Button(mod.isEnabled ? L.s("installed_disable") : L.s("installed_enable")) {
                        toggleMod(mod)
                    }
                    Divider()
                }
                Button(L.s("detail_show_in_finder")) {
                    NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: mod.folderURL.path)
                }
                Button(L.s("detail_unique_id")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(mod.manifest.uniqueID, forType: .string)
                }
            }
        }
    }

    private var compactModLabel: String {
        [mod.manifest.name, mod.subfolder, mod.manifest.author, mod.modType.displayName]
            .compactMap { $0 }
            .joined(separator: ", ")
    }

    private func toggleMod(_ mod: Mod) {
        if mod.isEnabled {
            appState.performDisableMod(mod)
        } else {
            appState.performEnableMod(mod)
        }
    }
}
