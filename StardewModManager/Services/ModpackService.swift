import Foundation

enum ModpackError: LocalizedError {
    case saveFailed(String)
    case loadFailed(String)
    case modpackNotFound
    case exportFailed(String)
    case importFailed(String)

    var errorDescription: String? {
        switch self {
        case .saveFailed(let msg): return "Failed to save modpack: \(msg)"
        case .loadFailed(let msg): return "Failed to load modpacks: \(msg)"
        case .modpackNotFound: return "Modpack not found."
        case .exportFailed(let msg): return "Failed to export modpack: \(msg)"
        case .importFailed(let msg): return "Failed to import modpack: \(msg)"
        }
    }
}

enum ModpackService {
    private static let modpacksFileName = "modpacks.json"

    // MARK: - Persistence

    static func loadModpacks(settings: AppSettings) -> [Modpack] {
        guard settings.isGamePathValid else { return [] }
        let fm = FileManager.default
        let fileURL = settings.modpacksDirectoryURL.appending(path: modpacksFileName)

        guard fm.fileExists(atPath: fileURL.path(percentEncoded: false)) else {
            return []
        }

        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode([Modpack].self, from: data)
        } catch {
            // Preserve corrupted file so the user can recover manually
            let backupURL = fileURL.deletingLastPathComponent().appendingPathComponent("modpacks.json.corrupt")
            try? FileManager.default.copyItem(at: fileURL, to: backupURL)
            return []
        }
    }

    static func saveModpacks(_ modpacks: [Modpack], settings: AppSettings) throws {
        try settings.requireGameFolder()
        let fm = FileManager.default
        let dirURL = settings.modpacksDirectoryURL

        if !fm.fileExists(atPath: dirURL.path(percentEncoded: false)) {
            do {
                try fm.createDirectory(at: dirURL, withIntermediateDirectories: true)
            } catch {
                throw ModpackError.saveFailed(error.localizedDescription)
            }
        }

        let fileURL = dirURL.appending(path: modpacksFileName)

        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(modpacks)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            throw ModpackError.saveFailed(error.localizedDescription)
        }
    }

    // MARK: - Create

    static func createModpack(name: String, description: String, from mods: [Mod], emblem: ModpackEmblem = .strawberry) -> Modpack {
        let entries = mods.filter { !$0.isBuiltIn }.map { mod in
            ModpackEntry(mod: mod, isEnabled: mod.isEnabled)
        }

        let now = Date()
        return Modpack(
            id: UUID(),
            name: name,
            description: description,
            entries: entries,
            source: .manual,
            includesFiles: false,
            bundleFolderName: nil,
            createdAt: now,
            updatedAt: now,
            emblemID: emblem.rawValue
        )
    }

    /// Older collections used an empty ID; newer ones use "nexus:<listing>".
    /// A listing can contain several independent SMAPI mods. Explicit component
    /// entries take precedence when a player has customized the collection.
    static func resolvedEntries(_ entries: [ModpackEntry], mods: [Mod]) -> [ModpackEntry] {
        guard !entries.isEmpty else { return [] }
        let byListing = Dictionary(grouping: mods.filter { $0.nexusModID != nil }, by: { $0.nexusModID! })
            .mapValues { listing in
                Dictionary(grouping: listing, by: { $0.id.lowercased() }).values
                    .compactMap(preferredCopy)
                    .sorted { $0.id.lowercased() < $1.id.lowercased() }
            }

        func isListing(_ entry: ModpackEntry) -> Bool {
            guard let id = entry.nexusModID else { return false }
            return entry.uniqueID.isEmpty || entry.uniqueID.lowercased() == "nexus:\(id)"
        }

        let explicitIDs = Set(entries.filter { !isListing($0) }.map { $0.uniqueID.lowercased() })
        var result: [ModpackEntry] = []
        var indexByID: [String: Int] = [:]
        func append(_ entry: ModpackEntry) {
            let id = entry.uniqueID.lowercased()
            if let index = indexByID[id] {
                // Saved profiles may contain both an enabled and disabled copy.
                if entry.isEnabled && !result[index].isEnabled { result[index] = entry }
            } else {
                indexByID[id] = result.count
                result.append(entry)
            }
        }

        for var entry in entries {
            guard isListing(entry), let listing = entry.nexusModID else {
                append(entry)
                continue
            }
            guard let installed = byListing[listing] else {
                entry.uniqueID = "nexus:\(listing)"
                append(entry)
                continue
            }
            for mod in installed where !explicitIDs.contains(mod.id.lowercased()) {
                append(ModpackEntry(mod: mod, isEnabled: entry.isEnabled, nexusFileID: entry.nexusFileID))
            }
        }
        return result
    }

    /// Prefer the enabled copy, otherwise the latest installed version.
    private static func preferredCopy(_ copies: [Mod]) -> Mod? {
        copies.first(where: \.isEnabled) ?? copies.max {
            $0.manifest.version.compare($1.manifest.version, options: .numeric) == .orderedAscending
        }
    }

    // MARK: - Apply

    struct ApplyPlan {
        let entries: [ModpackEntry]
        var moves: [(mod: Mod, enable: Bool)] = []
        var missing: [ModpackEntry] = []
        var alreadyCorrect = 0
    }

    /// Plans changes in execution order without moving folders or mutating installed mods.
    static func plan(for entries: [ModpackEntry], mods: [Mod]) -> ApplyPlan {
        // Distinct folders with one SMAPI ID are valid. A repeated reference still
        // represents only one installed copy and must only be moved once.
        var seen = Set<ObjectIdentifier>()
        let userMods = mods.filter { !$0.isBuiltIn && seen.insert(ObjectIdentifier($0)).inserted }
        let modsByID = Dictionary(grouping: userMods, by: { $0.id.lowercased() })
        let builtIns = mods.filter(\.isBuiltIn)
        var plan = ApplyPlan(entries: resolvedEntries(entries, mods: mods))
        let entryIDs = Set(plan.entries.map { $0.uniqueID.lowercased() })

        for entry in plan.entries {
            let id = entry.uniqueID.lowercased()
            guard let matched = modsByID[id] else {
                if builtIns.contains(where: { $0.id.caseInsensitiveCompare(entry.uniqueID) == .orderedSame }) {
                    plan.alreadyCorrect += 1
                } else if entry.isEnabled {
                    plan.missing.append(entry)
                }
                continue
            }

            let enabledCopies = matched.filter(\.isEnabled)
            if entry.isEnabled {
                if !enabledCopies.isEmpty {
                    // Retain the first enabled copy, even if another version is newer.
                    plan.alreadyCorrect += 1
                    plan.moves += enabledCopies.dropFirst().map { ($0, false) }
                } else if let candidate = preferredCopy(matched) {
                    plan.moves.append((candidate, true))
                }
            } else if enabledCopies.isEmpty {
                plan.alreadyCorrect += 1
            } else {
                plan.moves += enabledCopies.map { ($0, false) }
            }
        }

        for mod in userMods where mod.isEnabled && !entryIDs.contains(mod.id.lowercased()) {
            plan.moves.append((mod, false))
        }
        return plan
    }

    static func applyModpack(_ modpack: Modpack, mods: [Mod], settings: AppSettings) throws -> ApplyResult {
        try apply(plan(for: modpack.entries, mods: mods), settings: settings)
    }

    static func apply(_ plan: ApplyPlan, settings: AppSettings) throws -> ApplyResult {
        try settings.requireGameFolder()
        var enabled: [String] = []
        var disabled: [String] = []
        var failures: [ApplyFailure] = []
        for (mod, enable) in plan.moves {
            do {
                if enable {
                    try ModManagementService.enableMod(mod, settings: settings)
                    enabled.append(mod.manifest.name)
                } else {
                    try ModManagementService.disableMod(mod, settings: settings)
                    disabled.append(mod.manifest.name)
                }
            } catch {
                failures.append(ApplyFailure(name: mod.manifest.name, reason: error.localizedDescription))
            }
        }

        return ApplyResult(enabled: enabled, disabled: disabled, missing: plan.missing,
                           failures: failures, alreadyCorrect: plan.alreadyCorrect)
    }

    // MARK: - Delete

    static func deleteModpack(_ modpack: Modpack, settings: AppSettings) throws {
        try settings.requireGameFolder()
        var modpacks = loadModpacks(settings: settings)

        guard let index = modpacks.firstIndex(where: { $0.id == modpack.id }) else {
            throw ModpackError.modpackNotFound
        }

        // Remove bundled files if present, but only when the resolved path stays
        // strictly inside the modpacks directory. A persisted bundleFolderName is
        // untrusted and could otherwise point removeItem at an arbitrary location.
        // A rejected path just skips the file removal; the modpack is still removed.
        if let bundleName = modpack.bundleFolderName {
            let baseURL = settings.modpacksDirectoryURL.standardizedFileURL.resolvingSymlinksInPath()
            let bundleURL = settings.modpacksDirectoryURL.appending(path: bundleName)
                .standardizedFileURL.resolvingSymlinksInPath()
            let basePath = baseURL.path(percentEncoded: false)
            let bundlePath = bundleURL.path(percentEncoded: false)
            if bundlePath.hasPrefix(basePath + "/"),
               bundlePath != basePath,
               FileManager.default.fileExists(atPath: bundlePath) {
                try? FileManager.default.removeItem(at: bundleURL)
            }
        }

        modpacks.remove(at: index)
        try saveModpacks(modpacks, settings: settings)
    }

    // MARK: - Export

    static func exportAsJSON(_ modpack: Modpack, to url: URL) throws {
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(modpack)
            try data.write(to: url, options: .atomic)
        } catch {
            throw ModpackError.exportFailed(error.localizedDescription)
        }
    }

    static func exportAsZIP(_ modpack: Modpack, mods: [Mod], settings: AppSettings, to url: URL) throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? fm.removeItem(at: tempDir) }

        do {
            try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        } catch {
            throw ModpackError.exportFailed("Failed to create temp directory: \(error.localizedDescription)")
        }

        let modsByID = Dictionary(grouping: mods, by: { $0.id.lowercased() }).compactMapValues(preferredCopy)
        var exportedEntries = resolvedEntries(modpack.entries, mods: mods)
        let modsStaging = tempDir.appending(path: "Mods")
        try fm.createDirectory(at: modsStaging, withIntermediateDirectories: true)

        for index in exportedEntries.indices where exportedEntries[index].isEnabled {
            let entry = exportedEntries[index]
            guard let mod = modsByID[entry.uniqueID.lowercased()] else {
                throw ModpackError.exportFailed("Install \(entry.name) before exporting this profile with files.")
            }
            let sameVersion = entry.version == mod.manifest.version
            exportedEntries[index] = ModpackEntry(mod: mod, isEnabled: true, nexusFileID: sameVersion ? entry.nexusFileID : nil)
            // Mirror the subfolder so two mods sharing a folder name can't collide
            let relative = mod.subfolder.map { "\($0)/\(mod.folderName)" } ?? mod.folderName
            let destination = modsStaging.appending(path: relative)
            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: mod.folderURL, to: destination)
        }

        // Record the individual components so a recipient can reapply the same selection.
        var exportModpack = modpack
        exportModpack.entries = exportedEntries
        let manifestEncoder = JSONEncoder()
        manifestEncoder.dateEncodingStrategy = .iso8601
        manifestEncoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let manifestData = try manifestEncoder.encode(exportModpack)
        try manifestData.write(to: tempDir.appending(path: "modpack.json"), options: .atomic)

        // Finish the new archive on the destination volume before replacing a backup.
        let partial = url.deletingLastPathComponent().appending(path: ".smm-export-\(UUID().uuidString).zip")
        defer { try? fm.removeItem(at: partial) }

        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/ditto")
        process.arguments = ["-c", "-k", "--keepParent",
                             tempDir.path(percentEncoded: false),
                             partial.path(percentEncoded: false)]
        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            throw ModpackError.exportFailed("ditto returned exit code \(process.terminationStatus)")
        }
        if fm.fileExists(atPath: url.path(percentEncoded: false)) {
            _ = try fm.replaceItemAt(url, withItemAt: partial)
        } else {
            try fm.moveItem(at: partial, to: url)
        }
    }

    /// ZIP a subset of mods into a temp file for Bluetooth transfer
    static func zipMods(_ mods: [Mod]) throws -> URL {
        try zipModFolders(mods.map { (folderName: $0.folderName, folderURL: $0.folderURL, subfolder: $0.subfolder) })
    }

    /// ZIP mod folders by path — safe to call from any thread
    static func zipModFolders(_ folders: [(folderName: String, folderURL: URL, subfolder: String?)]) throws -> URL {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appending(path: "transfer_\(UUID().uuidString)")

        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let modsStaging = tempDir.appending(path: "Mods")
        try fm.createDirectory(at: modsStaging, withIntermediateDirectories: true)

        for folder in folders {
            // Mirror the subfolder so two mods sharing a folder name can't silently overwrite
            let relative = folder.subfolder.map { "\($0)/\(folder.folderName)" } ?? folder.folderName
            let destination = modsStaging.appending(path: relative)
            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: destination.path(percentEncoded: false)) {
                try fm.removeItem(at: destination)
            }
            try fm.copyItem(at: folder.folderURL, to: destination)
        }

        let zipURL = fm.temporaryDirectory.appending(path: "mods_transfer_\(UUID().uuidString).zip")

        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/ditto")
        process.arguments = ["-c", "-k", "--keepParent",
                             tempDir.path(percentEncoded: false),
                             zipURL.path(percentEncoded: false)]
        try process.run()
        process.waitUntilExit()

        try? fm.removeItem(at: tempDir)

        guard process.terminationStatus == 0 else {
            throw ModpackError.exportFailed("Failed to create transfer ZIP")
        }

        return zipURL
    }

    // MARK: - Import

    static func importFromJSON(at url: URL) throws -> Modpack {
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let decoded = try decoder.decode(Modpack.self, from: data)
            // Assign a fresh id so importing the same file twice can't create two
            // modpacks that collide on identity (which breaks ForEach/selection).
            // Untrusted: only the app itself ever sets a real bundle folder name.
            return Modpack(
                id: UUID(),
                name: decoded.name,
                description: decoded.description,
                entries: decoded.entries,
                source: .imported(fileName: url.lastPathComponent),
                includesFiles: decoded.includesFiles,
                bundleFolderName: nil,
                createdAt: decoded.createdAt,
                updatedAt: decoded.updatedAt,
                emblemID: decoded.emblemID
            )
        } catch let error as ModpackError {
            throw error
        } catch {
            throw ModpackError.importFailed(error.localizedDescription)
        }
    }

    static func importFromZIP(at url: URL, settings: AppSettings, existingMods: [Mod] = []) throws -> (Modpack, [Mod]) {
        try settings.requireGameFolder()
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? fm.removeItem(at: tempDir) }

        do {
            try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        } catch {
            throw ModpackError.importFailed("Failed to create temp directory: \(error.localizedDescription)")
        }

        // Extract ZIP using the validated extractor (zip-slip / symlink / zip-bomb guarded)
        do {
            try ArchiveService.extract(url, to: tempDir)
        } catch {
            throw ModpackError.importFailed(error.localizedDescription)
        }

        // Look for modpack.json in extracted contents (may be nested inside a folder from --keepParent)
        let modpackManifestURL = findFile(named: "modpack.json", in: tempDir, fm: fm)

        var modpack: Modpack
        if let manifestURL = modpackManifestURL {
            let data = try Data(contentsOf: manifestURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let decoded = try decoder.decode(Modpack.self, from: data)
            // Assign a fresh id: reusing the file's UUID lets a repeated import
            // create identity-colliding modpacks (breaks ForEach/selection).
            modpack = Modpack(
                id: UUID(),
                name: decoded.name,
                description: decoded.description,
                entries: decoded.entries,
                source: decoded.source,
                includesFiles: decoded.includesFiles,
                bundleFolderName: nil,
                createdAt: decoded.createdAt,
                updatedAt: decoded.updatedAt,
                emblemID: decoded.emblemID
            )
        } else {
            // No modpack.json — create one from discovered mods
            let now = Date()
            let baseName = url.deletingPathExtension().lastPathComponent
            modpack = Modpack(
                id: UUID(),
                name: baseName,
                description: "Imported from \(url.lastPathComponent)",
                entries: [],
                source: .imported(fileName: url.lastPathComponent),
                includesFiles: true,
                bundleFolderName: nil,
                createdAt: now,
                updatedAt: now
            )
        }

        // Find and import mod folders
        let modsDir = findDirectory(named: "Mods", in: tempDir, fm: fm) ?? tempDir
        var importedMods: [Mod] = []

        let modFolders = ModFolderScanner.findModFolders(in: modsDir, fm: fm)
        for modFolder in modFolders {
            do {
                let result = try ModManagementService.importMod(from: modFolder, settings: settings, existingMods: existingMods)
                importedMods.append(contentsOf: result.mods)
            } catch {
                // Skip individual mods that fail to import
                continue
            }
        }

        // Build entries from imported mods if modpack.json was absent
        if modpackManifestURL == nil {
            modpack.entries = importedMods.map { mod in
                ModpackEntry(mod: mod, isEnabled: true)
            }
        }

        modpack.source = .imported(fileName: url.lastPathComponent)
        modpack.includesFiles = true
        // Untrusted: a decoded modpack.json could carry an arbitrary bundle folder
        // name; only the app itself ever sets a real one.
        modpack.bundleFolderName = nil

        return (modpack, importedMods)
    }

    // MARK: - Helpers

    private static func findFile(named name: String, in directory: URL, fm: FileManager) -> URL? {
        guard let enumerator = fm.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }

        for case let fileURL as URL in enumerator {
            if fileURL.lastPathComponent == name {
                return fileURL
            }
        }
        return nil
    }

    private static func findDirectory(named name: String, in directory: URL, fm: FileManager) -> URL? {
        guard let enumerator = fm.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }

        for case let dirURL as URL in enumerator {
            if dirURL.lastPathComponent == name,
               (try? dirURL.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                return dirURL
            }
        }
        return nil
    }
}
