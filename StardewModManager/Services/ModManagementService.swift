import Foundation

enum ModManagementError: LocalizedError {
    case modNotFound
    case moveError(String)
    case deleteError(String)
    case importError(String)
    case invalidMod(String)

    var errorDescription: String? {
        switch self {
        case .modNotFound: return "Mod folder not found."
        case .moveError(let msg): return "Failed to move mod: \(msg)"
        case .deleteError(let msg): return "Failed to delete mod: \(msg)"
        case .importError(let msg): return "Failed to import mod: \(msg)"
        case .invalidMod(let msg): return "Invalid mod: \(msg)"
        }
    }
}

/// One nested mod that failed to import, so a multi-mod archive can report
/// partial success instead of discarding everything on the first failure.
struct ImportFailure {
    let name: String
    let reason: String
}

/// Result of importing (possibly several) mods: the ones that landed plus any
/// per-folder failures that were skipped so already-copied mods aren't lost.
struct ImportResult {
    let mods: [Mod]
    let failures: [ImportFailure]
}

enum ModManagementService {
    private static func components(of url: URL) -> [String] {
        url.standardizedFileURL.resolvingSymlinksInPath().pathComponents
    }

    private static func requireChild(_ url: URL, of roots: [URL]) throws {
        let path = components(of: url)
        let bases = roots.map(components(of:))
        guard !bases.contains(where: { $0.starts(with: path) }),
              bases.contains(where: { path.count > $0.count && path.starts(with: $0) }) else {
            throw ModManagementError.invalidMod("Expected a mod folder inside the library.")
        }
    }

    private static func libraryRoots(_ settings: AppSettings) -> [URL] {
        [settings.modsDirectoryURL, settings.disabledModsDirectoryURL]
    }

    private static func requireEditable(_ mod: Mod) throws {
        guard !mod.isBuiltIn else {
            throw ModManagementError.invalidMod("\(mod.manifest.name) (\(L.s("row_built_in")))")
        }
    }

    static func enableMod(_ mod: Mod, settings: AppSettings) throws {
        try requireEditable(mod)
        try settings.requireGameFolder()
        let fm = FileManager.default
        try ensureDirectoryExists(settings.modsDirectoryURL, fm: fm)
        try moveMod(mod, toBase: settings.modsDirectoryURL, fromBase: settings.disabledModsDirectoryURL, fm: fm)
        mod.isEnabled = true
    }

    static func disableMod(_ mod: Mod, settings: AppSettings) throws {
        try requireEditable(mod)
        try settings.requireGameFolder()
        let fm = FileManager.default
        try ensureDirectoryExists(settings.disabledModsDirectoryURL, fm: fm)
        try moveMod(mod, toBase: settings.disabledModsDirectoryURL, fromBase: settings.modsDirectoryURL, fm: fm)
        mod.isEnabled = false
    }

    /// Move a mod between the Mods and Disabled Mods directories, mirroring its
    /// relative subfolder path so the user's folder organization survives the round-trip.
    private static func moveMod(_ mod: Mod, toBase destinationBase: URL, fromBase sourceBase: URL, fm: FileManager) throws {
        try requireChild(mod.folderURL, of: [sourceBase, destinationBase])
        try requireChild(mod.folderURL, of: [sourceBase])
        let sourceParent = mod.folderURL.deletingLastPathComponent()
        var destParent = destinationBase
        var legacyFolder: URL?
        if let subfolder = mod.subfolder, !subfolder.isEmpty {
            destParent = destinationBase.appending(path: subfolder)
            try requireChild(destParent, of: [destinationBase])
            let flat = destinationBase.appending(path: mod.folderName)
            try requireChild(flat, of: [destinationBase])
            // A grouping folder which contains the destination must stay in place.
            if !components(of: destParent).starts(with: components(of: flat)),
               let occupant = ManifestParser.parse(at: flat.appending(path: "manifest.json")),
               occupant.uniqueID.caseInsensitiveCompare(mod.id) == .orderedSame {
                legacyFolder = flat
            }
        }
        try ensureDirectoryExists(destParent, fm: fm)

        let safe = try collisionSafeDestination(parent: destParent, folderName: mod.folderName, uniqueID: mod.id, roots: [destinationBase], fm: fm)
        let destination = safe.url
        try moveFolder(mod.folderURL, into: safe, legacyFolder: legacyFolder, fm: fm)
        mod.folderURL = destination
        mod.folderName = destination.lastPathComponent

        removeEmptyAncestors(of: sourceParent, upTo: sourceBase, fm: fm)
    }

    /// A destination path plus, when a stale same-ID occupant had to be moved aside,
    /// the backup on the same volume so a failed move can restore it.
    private struct SafeDestination {
        let url: URL
        let displacedBackup: URL?
    }

    /// Pick a destination that never silently deletes another mod: an occupant with the
    /// same uniqueID is staged so its user settings survive. Other occupants keep
    /// their place and the incoming folder gets an available numbered name.
    private static func collisionSafeDestination(parent: URL, folderName: String, uniqueID: String, roots: [URL], fm: FileManager) throws -> SafeDestination {
        let candidate = parent.appending(path: folderName)
        try requireChild(candidate, of: roots)
        guard fm.fileExists(atPath: candidate.path(percentEncoded: false)) else {
            return SafeDestination(url: candidate, displacedBackup: nil)
        }

        if let occupant = ManifestParser.parse(at: candidate.appending(path: "manifest.json")),
           occupant.uniqueID.caseInsensitiveCompare(uniqueID) == .orderedSame {
            return SafeDestination(url: candidate, displacedBackup: try stageFolder(candidate, fm: fm))
        }

        for n in 2...99 {
            let alternative = parent.appending(path: "\(folderName) \(n)")
            if !fm.fileExists(atPath: alternative.path(percentEncoded: false)) {
                try requireChild(alternative, of: roots)
                return SafeDestination(url: alternative, displacedBackup: nil)
            }
        }
        throw ModManagementError.moveError("Too many name collisions for \(folderName)")
    }

    private static func stageFolder(_ folder: URL, fm: FileManager) throws -> URL {
        let backup = folder.deletingLastPathComponent().appending(path: ".smm-previous-\(UUID().uuidString)")
        try fm.moveItem(at: folder, to: backup)
        return backup
    }

    /// Keep different configurations alongside the active one. Carry earlier
    /// config backups forward too so a later mod update cannot discard them.
    private static func carryConfigs(from old: URL, to incoming: URL, copied: inout [URL], fm: FileManager) throws {
        let files = try fm.contentsOfDirectory(at: old, includingPropertiesForKeys: nil)
        let configs = files.filter {
            let name = $0.lastPathComponent
            return name == "config.json" || name.range(of: #"^config\.previous(?:-[0-9]+)?\.json$"#, options: .regularExpression) != nil
        }.sorted { $0.lastPathComponent < $1.lastPathComponent }

        for original in configs {
            var index = original.lastPathComponent == "config.json" ? 0 : 1
            while true {
                let name = switch index {
                case 0: "config.json"
                case 1: "config.previous.json"
                default: "config.previous-\(index).json"
                }
                let candidate = incoming.appending(path: name)
                if !fm.fileExists(atPath: candidate.path(percentEncoded: false)) {
                    try fm.copyItem(at: original, to: candidate)
                    copied.append(candidate)
                    break
                }
                if fm.contentsEqual(atPath: original.path(percentEncoded: false), andPath: candidate.path(percentEncoded: false)) {
                    break
                }
                index += 1
            }
        }
    }

    private static func moveFolder(_ source: URL, into safe: SafeDestination, legacyFolder: URL? = nil, fm: FileManager) throws {
        var displaced: [(original: URL, backup: URL)] = []
        if let backup = safe.displacedBackup { displaced.append((safe.url, backup)) }
        var copiedConfigs: [URL] = []
        do {
            if let legacyFolder {
                displaced.append((legacyFolder, try stageFolder(legacyFolder, fm: fm)))
            }
            for prior in displaced {
                try carryConfigs(from: prior.backup, to: source, copied: &copiedConfigs, fm: fm)
            }
            try fm.moveItem(at: source, to: safe.url)
        } catch {
            for copy in copiedConfigs { try? fm.removeItem(at: copy) }
            var messages = [error.localizedDescription]
            for prior in displaced {
                do {
                    try fm.moveItem(at: prior.backup, to: prior.original)
                } catch {
                    messages.append("Previous files remain at \(prior.backup.path(percentEncoded: false)).")
                }
            }
            throw ModManagementError.moveError(messages.joined(separator: " "))
        }
        for prior in displaced { try? fm.removeItem(at: prior.backup) }
    }

    /// Remove intermediate directories left empty after a move, walking up from
    /// `directory` to (but never including) `baseDir`. Uses rmdir(2), which fails on
    /// non-empty directories, so content added concurrently is never deleted.
    private static func removeEmptyAncestors(of directory: URL, upTo baseDir: URL, fm: FileManager) {
        // Normalize away trailing slashes so a base path like "…/Mods/" can never be
        // mistaken for a child of itself and rmdir'd out from under the app.
        func normalized(_ path: String) -> String {
            var p = path
            while p.count > 1 && p.hasSuffix("/") { p.removeLast() }
            return p
        }
        let basePath = normalized(baseDir.resolvingSymlinksInPath().path(percentEncoded: false))
        var current = directory.resolvingSymlinksInPath()

        while true {
            let currentPath = normalized(current.path(percentEncoded: false))
            // Stop at (and never operate on) the base directory itself.
            guard currentPath != basePath, currentPath.hasPrefix(basePath + "/") else { break }
            guard let contents = try? fm.contentsOfDirectory(atPath: current.path(percentEncoded: false)) else { break }
            guard contents.allSatisfy({ $0 == ".DS_Store" }) else { break }
            if contents.contains(".DS_Store") {
                try? fm.removeItem(at: current.appending(path: ".DS_Store"))
            }
            let removed = current.withUnsafeFileSystemRepresentation { ptr -> Bool in
                guard let ptr else { return false }
                return rmdir(ptr) == 0
            }
            guard removed else { break }
            current = current.deletingLastPathComponent()
        }
    }

    static func deleteMod(_ mod: Mod, settings: AppSettings) throws {
        try requireEditable(mod)
        try settings.requireGameFolder()
        try requireChild(mod.folderURL, of: libraryRoots(settings))
        do {
            try FileManager.default.removeItem(at: mod.folderURL)
        } catch {
            throw ModManagementError.deleteError(error.localizedDescription)
        }
    }

    // MARK: - Trash Staging (for undo)

    static var trashStagingURL: URL {
        FileManager.default.temporaryDirectory.appending(path: "StardewModManager_trash")
    }

    static func trashMod(_ mod: Mod, settings: AppSettings) throws -> URL {
        try requireEditable(mod)
        try settings.requireGameFolder()
        try requireChild(mod.folderURL, of: libraryRoots(settings))
        let fm = FileManager.default
        try ensureDirectoryExists(trashStagingURL, fm: fm)

        let destination = trashStagingURL.appending(path: "\(UUID().uuidString)_\(mod.folderName)")
        do {
            try fm.moveItem(at: mod.folderURL, to: destination)
            return destination
        } catch {
            throw ModManagementError.deleteError(error.localizedDescription)
        }
    }

    /// Restores a trashed mod folder, returning the URL it actually landed at
    /// (may differ from `destinationURL` if a different mod now occupies it).
    @discardableResult
    static func restoreFromTrash(stagingURL: URL, to destinationURL: URL, settings: AppSettings) throws -> URL {
        try settings.requireGameFolder()
        try requireChild(stagingURL, of: [trashStagingURL])
        let roots = libraryRoots(settings)
        try requireChild(destinationURL, of: roots)
        let fm = FileManager.default
        let parentDir = destinationURL.deletingLastPathComponent()
        try ensureDirectoryExists(parentDir, fm: fm)

        let uniqueID = ManifestParser.parse(at: stagingURL.appending(path: "manifest.json"))?.uniqueID ?? ""
        let safe = try collisionSafeDestination(
            parent: parentDir,
            folderName: destinationURL.lastPathComponent,
            uniqueID: uniqueID,
            roots: roots,
            fm: fm
        )
        try moveFolder(stagingURL, into: safe, fm: fm)
        return safe.url
    }

    static func emptyTrash(stagingURLs: [URL]) {
        let fm = FileManager.default
        for url in stagingURLs where (try? requireChild(url, of: [trashStagingURL])) != nil {
            try? fm.removeItem(at: url)
        }
    }

    static func importMod(from sourceURL: URL, settings: AppSettings, existingMods: [Mod] = [], enableNewMods: Bool = true) throws -> ImportResult {
        try settings.requireGameFolder()
        let fm = FileManager.default
        let destination = enableNewMods ? settings.modsDirectoryURL : settings.disabledModsDirectoryURL
        try ensureDirectoryExists(destination, fm: fm)

        if sourceURL.pathExtension.lowercased() == "zip" {
            return try importFromZip(sourceURL, settings: settings, existingMods: existingMods, enableNewMods: enableNewMods, fm: fm)
        } else {
            return try importFromFolder(sourceURL, settings: settings, existingMods: existingMods, enableNewMods: enableNewMods, fm: fm)
        }
    }

    private static func importFromFolder(_ folderURL: URL, settings: AppSettings, existingMods: [Mod], enableNewMods: Bool, fm: FileManager) throws -> ImportResult {
        let roots = libraryRoots(settings)
        let sourcePath = components(of: folderURL)
        guard !roots.contains(where: { components(of: $0).starts(with: sourcePath) }) else {
            throw ModManagementError.invalidMod("Select a mod inside the library folder.")
        }
        let manifestURL = folderURL.appending(path: "manifest.json")

        // If manifest.json exists at top level, import directly
        if fm.fileExists(atPath: manifestURL.path(percentEncoded: false)) {
            guard let manifest = ManifestParser.parse(at: manifestURL) else {
                throw ModManagementError.invalidMod("Could not parse manifest.json")
            }

            // Already installed — replace it in place, keeping its location, folder name,
            // subfolder, and enabled state (avoids creating a duplicate copy at the root).
            // Prefer the enabled instance when stale duplicates exist.
            let matches: (Mod) -> Bool = {
                !$0.isBuiltIn
                    && $0.id.caseInsensitiveCompare(manifest.uniqueID) == .orderedSame
                    && fm.fileExists(atPath: $0.folderURL.path(percentEncoded: false))
            }
            if let existing = existingMods.first(where: { matches($0) && $0.isEnabled })
                ?? existingMods.first(where: matches) {
                try requireChild(existing.folderURL, of: roots)
                if components(of: existing.folderURL) == sourcePath {
                    return ImportResult(mods: [existing], failures: [])
                }
                let destination = try installCopy(from: folderURL, to: existing.folderURL, uniqueID: manifest.uniqueID, roots: roots, fm: fm)

                return ImportResult(mods: [Mod(
                    manifest: manifest,
                    folderName: destination.lastPathComponent,
                    folderURL: destination,
                    isEnabled: existing.isEnabled,
                    subfolder: existing.subfolder
                )], failures: [])
            }

            let base = enableNewMods ? settings.modsDirectoryURL : settings.disabledModsDirectoryURL
            let destination = try installCopy(from: folderURL, to: base.appending(path: folderURL.lastPathComponent), uniqueID: manifest.uniqueID, roots: roots, fm: fm)
            return ImportResult(mods: [Mod(manifest: manifest, folderName: destination.lastPathComponent, folderURL: destination, isEnabled: enableNewMods)], failures: [])
        }

        // No top-level manifest — search for nested mod folders
        let nestedFolders = ModFolderScanner.findModFolders(in: folderURL, fm: fm)
        guard !nestedFolders.isEmpty else {
            throw ModManagementError.invalidMod("No manifest.json found in \(folderURL.lastPathComponent)")
        }

        // Import each nested mod independently so one bad folder can't discard the
        // mods already copied; collect per-folder failures to surface to the user.
        var importedMods: [Mod] = []
        var failures: [ImportFailure] = []
        for nestedFolder in nestedFolders {
            do {
                let result = try importFromFolder(nestedFolder, settings: settings, existingMods: existingMods, enableNewMods: enableNewMods, fm: fm)
                importedMods.append(contentsOf: result.mods)
                failures.append(contentsOf: result.failures)
            } catch {
                let name = ManifestParser.parse(at: nestedFolder.appending(path: "manifest.json"))?.name
                    ?? nestedFolder.lastPathComponent
                failures.append(ImportFailure(name: name, reason: error.localizedDescription))
            }
        }
        return ImportResult(mods: importedMods, failures: failures)
    }

    /// Finish copying before displacing an installed copy. A failed copy therefore
    /// leaves no partial mod in the library and cannot prevent rollback.
    @discardableResult
    private static func installCopy(from source: URL, to destination: URL, uniqueID: String, roots: [URL], fm: FileManager) throws -> URL {
        try requireChild(destination, of: roots)
        let staging = destination.deletingLastPathComponent().appending(path: ".smm-import-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: staging) }
        try fm.copyItem(at: source, to: staging)
        let safe = try collisionSafeDestination(parent: destination.deletingLastPathComponent(), folderName: destination.lastPathComponent, uniqueID: uniqueID, roots: roots, fm: fm)
        try moveFolder(staging, into: safe, fm: fm)
        return safe.url
    }

    private static func importFromZip(_ zipURL: URL, settings: AppSettings, existingMods: [Mod], enableNewMods: Bool, fm: FileManager) throws -> ImportResult {
        let tempDir = fm.temporaryDirectory.appending(path: UUID().uuidString)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        // Extract using the validated extractor (zip-slip / symlink / zip-bomb guarded)
        do {
            try ArchiveService.extract(zipURL, to: tempDir)
        } catch {
            throw ModManagementError.importError(error.localizedDescription)
        }

        // Find all manifest.json files in the extracted contents
        let modFolders = ModFolderScanner.findModFolders(in: tempDir, fm: fm)

        if modFolders.isEmpty {
            throw ModManagementError.invalidMod("No mods found in ZIP (no manifest.json files)")
        }

        // Continue past a failing nested mod so already-copied mods aren't lost;
        // aggregate the failures for the caller to surface.
        var importedMods: [Mod] = []
        var failures: [ImportFailure] = []
        for modFolder in modFolders {
            do {
                let result = try importFromFolder(modFolder, settings: settings, existingMods: existingMods, enableNewMods: enableNewMods, fm: fm)
                importedMods.append(contentsOf: result.mods)
                failures.append(contentsOf: result.failures)
            } catch {
                let name = ManifestParser.parse(at: modFolder.appending(path: "manifest.json"))?.name
                    ?? modFolder.lastPathComponent
                failures.append(ImportFailure(name: name, reason: error.localizedDescription))
            }
        }

        return ImportResult(mods: importedMods, failures: failures)
    }

    /// Peek into a zip to extract mod names without installing
    static func peekModNames(from zipURL: URL) -> [String] {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appending(path: "peek_\(UUID().uuidString)")
        defer { try? fm.removeItem(at: tempDir) }

        do {
            try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
            try ArchiveService.extract(zipURL, to: tempDir)

            let modDirs = ModFolderScanner.findModFolders(in: tempDir, fm: fm)
            return modDirs.compactMap { dir in
                let manifestURL = dir.appending(path: "manifest.json")
                guard let manifest = ManifestParser.parse(at: manifestURL) else { return nil }
                return manifest.name
            }
        } catch {
            return []
        }
    }

    private static func ensureDirectoryExists(_ url: URL, fm: FileManager) throws {
        if !fm.fileExists(atPath: url.path(percentEncoded: false)) {
            try fm.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }
}
