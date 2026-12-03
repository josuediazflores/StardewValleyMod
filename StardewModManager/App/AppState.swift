import Foundation
import SwiftUI

enum SidebarItem: String, CaseIterable, Identifiable {
    case modpacks = "Modpacks"
    case installedMods = "Mods"
    case browseNexus = "Browse Nexus"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .modpacks: L.s("sidebar_modpacks")
        case .installedMods: L.s("sidebar_mods")
        case .browseNexus: L.s("sidebar_browse")
        }
    }

    var icon: String {
        switch self {
        case .modpacks: return "archivebox.fill"
        case .installedMods: return "hammer.fill"
        case .browseNexus: return "globe"
        }
    }
}

@Observable
@MainActor
final class AppState {

    static let junimoNames = [
        "Junimo_Green", "Junimo_Blue", "Junimo_Red",
        "Junimo_Orange", "Junimo_Yellow", "Junimo_White",
        "Junimo_Cyan", "Junimo_Purple", "Junimo_Pink"
    ]

    let selectedJunimoName = junimoNames.randomElement()!

    let settings: AppSettings
    var mods: [Mod] = []
    var sidebarSelection: SidebarItem? = .modpacks
    var selectedModFolder: URL?
    var searchText = ""
    var filterMode: ModFilter = .all
    var sortOption: ModSortOption = .name
    var isLoading = false
    @ObservationIgnored var profileApplication: Task<Bool, Never>?
    @ObservationIgnored var lastImportTask: Task<ImportResult, Never>?
    @ObservationIgnored var outstandingImports = 0
    var isImporting = false
    var showImportPicker = false
    var errorMessage: String?

    // Toast notification state
    var toasts: [ToastMessage] = []

    // Update checking state
    var modUpdates: [String: ModUpdateInfo] = [:]
    var isCheckingUpdates = false

    // App update state
    var availableUpdate: AppUpdate?
    var showAppUpdatePrompt = false

    // SMAPI install state
    var isSMAPIInstalling = false
    var smapiInstallError: String?

    // NXM protocol state
    var showModpackPicker = false
    struct StagedNexusDownload {
        let url: URL
        let names: [String]
        var accepted = false
    }
    var nexusDownloads: [StagedNexusDownload] = []

    // Web download sheet state
    var showWebDownloadSheet = false
    var webDownloadModName: String?
    var webDownloadURL: URL?

    // Nexus file picker state (shown when a mod has no unambiguous main file)
    var showNexusFilePicker = false
    var nexusFilePickerFiles: [NexusModFileInfo] = []
    var nexusFilePickerModId: Int?

    // Nexus state
    var nexusEssentialMods: [NexusModInfo] = []
    var nexusTrendingMods: [NexusModInfo] = []
    var nexusLatestMods: [NexusModInfo] = []
    var nexusSearch = NexusSearch()
    @ObservationIgnored var nexusSearchTask: Task<Void, Never>?
    var nexusSearchText = "" {
        didSet {
            if !nexusSearch.query.isEmpty, trimmedNexusSearchText != nexusSearch.query {
                clearNexusSearch()
            }
        }
    }
    var trimmedNexusSearchText: String {
        nexusSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    var isNexusLoading = false
    var isNexusLoadingMore = false
    var nexusError: String?
    var nexusHasMore = true

    let nexusAPI = NexusAPIService()
    let externalDownloader = ExternalDownloadService()

    // Modpack state
    var modpacks: [Modpack] = []
    var activeModpackID: UUID? {
        didSet { settings.savedActiveModpackID = activeModpackID }
    }
    var selectedModpackID: UUID?
    var isModpackLoading = false
    var modpackError: String?
    var expandedModpackID: UUID? = nil

    var isUpdating = false
    var updateError: String?

    struct PendingDeletion: Identifiable {
        let id: UUID
        let mods: [Mod]
        let originalURLs: [URL]
        let wasEnabled: [Bool]
        let stagingURLs: [URL]
        /// Modpack membership stripped on delete, captured so undo can restore it.
        let removedEntries: [(modpackID: UUID, entry: ModpackEntry)]
    }

    var pendingDeletions: [PendingDeletion] = []

    init(settings: AppSettings = AppSettings()) {
        self.settings = settings
        // Feed the Nexus API key to the actor from one place: push the current key now (loaded
        // from the Keychain by AppSettings) and again whenever it changes, so the individual
        // request paths don't each have to re-push it before every call.
        let api = nexusAPI
        settings.onNexusAPIKeyChange = { key in
            Task { await api.setAPIKey(key) }
        }
        if let key = settings.nexusAPIKey {
            Task { await api.setAPIKey(key) }
        }
    }

    // MARK: - Mod Library

    func hasGameFolderForAction() -> Bool {
        guard settings.isGamePathValid else {
            errorMessage = InvalidGameFolder().localizedDescription
            return false
        }
        return true
    }

    private func matchesFilters(_ mod: Mod, query: String) -> Bool {
        if !query.isEmpty,
           !mod.manifest.name.lowercased().contains(query),
           !mod.manifest.author.lowercased().contains(query),
           !(mod.manifest.description?.lowercased().contains(query) ?? false) {
            return false
        }
        switch filterMode {
        case .all: return true
        case .enabled: return mod.isEnabled
        case .disabled: return !mod.isEnabled
        case .codeMods: return mod.modType == .codeMod
        case .contentPacks: return mod.modType == .contentPack
        case .updates: return modUpdates[mod.id] != nil
        }
    }

    var filteredMods: [Mod] {
        let query = searchText.lowercased()
        var result = mods.filter { matchesFilters($0, query: query) }

        switch sortOption {
        case .name:
            result.sort { $0.manifest.name.localizedCaseInsensitiveCompare($1.manifest.name) == .orderedAscending }
        case .dateAdded:
            result.sort { $0.dateAdded > $1.dateAdded }
        }

        return result
    }

    var selectedMod: Mod? {
        guard let folder = selectedModFolder, let mod = mods.first(where: { $0.installationFolder == folder }),
              matchesFilters(mod, query: searchText.lowercased()) else { return nil }
        return mod
    }

    func editableMods(at folders: Set<URL>) -> [Mod] {
        guard !folders.isEmpty else { return [] }
        let query = searchText.lowercased()
        return mods.filter { !$0.isBuiltIn && folders.contains($0.installationFolder) && matchesFilters($0, query: query) }
    }

    var enabledCount: Int { mods.filter { $0.isEnabled }.count }
    var disabledCount: Int { mods.filter { !$0.isEnabled }.count }

    // MARK: - Mod Loading

    func loadMods() {
        isLoading = true
        errorMessage = nil

        mods = ModDiscoveryService.discoverMods(settings: settings)
        DependencyResolver.resolveAll(mods: mods)
        loadModpacks()

        isLoading = false
    }

    /// A move can replace a stale same-ID copy on disk; drop any in-memory Mod
    /// whose backing folder no longer exists so the list can't show phantoms.
    func finishMove(of mod: Mod, from previousFolder: URL) {
        let fm = FileManager.default
        let destination = mod.installationFolder
        let selectedMoved = selectedModFolder == previousFolder
        let displaced = mods.filter {
            $0 !== mod
                && $0.id.caseInsensitiveCompare(mod.id) == .orderedSame
                && ($0.installationFolder == destination
                    || !fm.fileExists(atPath: $0.folderURL.path(percentEncoded: false)))
        }
        mods.removeAll { candidate in displaced.contains { $0 === candidate } }
        if selectedMoved {
            selectedModFolder = destination
        } else if displaced.contains(where: { $0.installationFolder == selectedModFolder }) {
            selectedModFolder = nil
        }
    }

    // MARK: - Game Launch

    func launchGame() {
        SoundService.play(.bigSelect)
        do {
            try GameLauncherService.launch(settings: settings)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Toasts

    func showToast(_ message: String, type: ToastType = .info, undoAction: (() -> Void)? = nil) {
        let toast = ToastMessage(message: message, type: type, undoAction: undoAction)
        toasts.append(toast)

        let toastID = toast.id
        let duration = toast.displayDuration
        Task {
            try? await Task.sleep(for: .seconds(duration))
            dismissToast(id: toastID)
        }
    }

    func dismissToast(id: UUID) {
        withAnimation {
            toasts.removeAll { $0.id == id }
        }
    }

}
