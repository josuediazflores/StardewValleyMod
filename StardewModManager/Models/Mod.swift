import Foundation

enum ModType: String, CaseIterable, Identifiable {
    case codeMod = "Code Mod"
    case contentPack = "Content Pack"
    case unknown = "Unknown"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .codeMod: L.s("mod_type_code")
        case .contentPack: L.s("mod_type_content")
        case .unknown: L.s("mod_type_unknown")
        }
    }
}

enum DependencyStatus: Equatable {
    case satisfied
    case missing
    case disabled
    case duplicate
    case versionMismatch(required: String, installed: String)

    var issueDescription: String? {
        switch self {
        case .satisfied: return nil
        case .missing: return L.s("modpack_missing")
        case .disabled: return L.s("detail_disabled")
        case .duplicate: return L.s("dependency_duplicate")
        case let .versionMismatch(required, installed):
            return L.s("dependency_versions", required, installed)
        }
    }
}

struct ResolvedDependency: Identifiable {
    let entry: ModDependencyEntry
    let status: DependencyStatus
    let modName: String?

    var id: String { entry.uniqueID }

    var blocksLoading: Bool {
        // SMAPI also checks the minimum version of optional dependencies when present.
        if case .versionMismatch = status { return true }
        return entry.isRequired && status != .satisfied
    }
}

enum ModFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case enabled = "Enabled"
    case disabled = "Disabled"
    case codeMods = "Code Mods"
    case contentPacks = "Content Packs"
    case updates = "Updates"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .all: L.s("filter_all")
        case .enabled: L.s("filter_enabled")
        case .disabled: L.s("filter_disabled")
        case .codeMods: L.s("filter_code_mods")
        case .contentPacks: L.s("filter_content_packs")
        case .updates: L.s("filter_updates")
        }
    }

    var emptyMessage: String {
        switch self {
        case .all: L.s("installed_no_mods")
        case .enabled: L.s("empty_enabled")
        case .disabled: L.s("empty_disabled")
        case .codeMods: L.s("empty_code")
        case .contentPacks: L.s("empty_packs")
        case .updates: L.s("empty_updates")
        }
    }

    var shortLabel: String {
        switch self {
        case .all: L.s("filter_all")
        case .enabled: L.s("filter_enabled")
        case .disabled: L.s("filter_disabled")
        case .codeMods: L.s("filter_code_short")
        case .contentPacks: L.s("filter_packs_short")
        case .updates: L.s("filter_updates_short")
        }
    }
}

enum ModSortOption: String, CaseIterable, Identifiable {
    case name = "Name"
    case dateAdded = "Date Added"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .name: L.s("sort_name")
        case .dateAdded: L.s("sort_date_added")
        }
    }
}

@Observable
final class Mod: Identifiable, Hashable {
    let id: String
    let manifest: ModManifest
    var folderName: String
    var folderURL: URL
    var isEnabled: Bool
    let isBuiltIn: Bool
    /// Relative parent path inside the Mods (or Disabled Mods) directory, e.g. "Gameplay/Combat". nil for root-level mods.
    var subfolder: String?
    let dateAdded: Date

    var resolvedDependencies: [ResolvedDependency] = []

    /// SMAPI IDs identify mods across profiles. Installed rows identify one folder on disk.
    var installationFolder: URL {
        URL(filePath: folderURL.path(percentEncoded: false), directoryHint: .isDirectory).standardizedFileURL
    }

    var modType: ModType {
        if manifest.entryDll != nil { return .codeMod }
        if manifest.contentPackFor != nil { return .contentPack }
        return .unknown
    }

    var nexusModID: Int? {
        guard let keys = manifest.updateKeys else { return nil }
        for key in keys {
            let parts = key.split(separator: ":")
            if parts.count == 2, parts[0].lowercased() == "nexus", let id = Int(parts[1]) {
                return id
            }
        }
        return nil
    }

    init(manifest: ModManifest, folderName: String, folderURL: URL, isEnabled: Bool, subfolder: String? = nil, dateAdded: Date = Date()) {
        self.id = manifest.uniqueID
        self.manifest = manifest
        self.folderName = folderName
        self.folderURL = folderURL
        self.isEnabled = isEnabled
        self.isBuiltIn = manifest.uniqueID.lowercased().hasPrefix("smapi.")
        self.subfolder = subfolder
        self.dateAdded = dateAdded
    }

    static func == (lhs: Mod, rhs: Mod) -> Bool {
        lhs.id == rhs.id && lhs.isEnabled == rhs.isEnabled
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}
