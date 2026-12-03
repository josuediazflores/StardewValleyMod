import Foundation

struct ModpackEntry: Codable, Identifiable, Hashable {
    var uniqueID: String
    let name: String
    let version: String?
    let nexusModID: Int?
    let nexusFileID: Int?
    var isEnabled: Bool

    var id: String { uniqueID }
}

extension ModpackEntry {
    /// Builds an entry from an installed `Mod`, the common case across the modpack call sites.
    /// The synthetic-id path (Nexus collections, which have no backing `Mod`) still constructs
    /// the entry directly via the memberwise initializer.
    init(mod: Mod, isEnabled: Bool, nexusFileID: Int? = nil) {
        self.init(
            uniqueID: mod.id,
            name: mod.manifest.name,
            version: mod.manifest.version,
            nexusModID: mod.nexusModID,
            nexusFileID: nexusFileID,
            isEnabled: isEnabled
        )
    }
}

enum ModpackSource: Codable, Hashable {
    case manual
    case imported(fileName: String)
    case nexusCollection(collectionId: Int)
    case externalURL(urlString: String)
    case currentProfile
}

enum ModpackEmblem: String, CaseIterable {
    case strawberry
    case chicken
    case wateringCan
}

struct Modpack: Codable, Identifiable, Hashable {
    let id: UUID
    var name: String
    var description: String
    var entries: [ModpackEntry]
    var source: ModpackSource
    var includesFiles: Bool
    var bundleFolderName: String?
    let createdAt: Date
    var updatedAt: Date
    // Keep unknown IDs intact when importing and sharing profiles from newer versions.
    var emblemID: String?

    var emblem: ModpackEmblem {
        get { emblemID.flatMap(ModpackEmblem.init(rawValue:)) ?? .strawberry }
        set { emblemID = newValue.rawValue }
    }

    static func == (lhs: Modpack, rhs: Modpack) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

struct ApplyFailure {
    let name: String
    let reason: String
}

struct ApplyResult {
    let enabled: [String]
    let disabled: [String]
    let missing: [ModpackEntry]
    let failures: [ApplyFailure]
    let alreadyCorrect: Int
}

struct TrustWarning {
    let sourceURL: String
    let message: String
    let risks: [String]

    static func forURL(_ urlString: String) -> TrustWarning {
        let lowered = urlString.lowercased()
        let host = URL(string: urlString)?.host?.lowercased()

        // Match on the parsed host (and its subdomains) so a crafted path or query
        // like "evil.com/nexusmods.com" can't masquerade as a trusted source.
        func hostMatches(_ domain: String) -> Bool {
            guard let host else { return false }
            return host == domain || host.hasSuffix("." + domain)
        }

        if hostMatches("drive.google.com") {
            return TrustWarning(
                sourceURL: urlString,
                message: "This file is hosted on Google Drive. Google Drive links can be modified by the uploader at any time.",
                risks: [
                    "The file contents may have changed since it was originally shared.",
                    "Google Drive files are not scanned for mod compatibility.",
                    "The uploader's identity cannot be verified."
                ]
            )
        }

        if hostMatches("nexusmods.com") {
            return TrustWarning(
                sourceURL: urlString,
                message: "This file is from Nexus Mods, a trusted modding platform.",
                risks: [
                    "Always check mod compatibility with your game version.",
                    "Review the mod page for any known issues before installing."
                ]
            )
        }

        if lowered.hasSuffix(".zip") || lowered.hasSuffix(".7z") || lowered.hasSuffix(".rar") {
            return TrustWarning(
                sourceURL: urlString,
                message: "This is a direct link to an archive file. Exercise caution with direct downloads from unknown sources.",
                risks: [
                    "The file source cannot be verified.",
                    "Archive contents may include unexpected or malicious files.",
                    "No automatic virus scanning is performed.",
                    "The file may not be compatible with your game version."
                ]
            )
        }

        return TrustWarning(
            sourceURL: urlString,
            message: "This file is from an unrecognized source. Proceed with caution.",
            risks: [
                "The source has not been verified as a trusted modding platform.",
                "File contents and safety cannot be guaranteed.",
                "No automatic virus scanning is performed.",
                "The file may not be compatible with your game version."
            ]
        )
    }
}
