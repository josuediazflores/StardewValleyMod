import Foundation
import SwiftUI

extension AppState {

    // MARK: - Mod Toggle / Enable & Disable

    func toggleMod(_ mod: Mod) -> DependencyWarning? {
        if mod.isEnabled {
            return checkAndDisableMod(mod)
        } else {
            return checkAndEnableMod(mod)
        }
    }

    func checkAndDisableMod(_ mod: Mod) -> DependencyWarning? {
        return DependencyResolver.checkDisableImpact(mod: mod, allMods: mods)
    }

    func checkAndEnableMod(_ mod: Mod) -> DependencyWarning? {
        return DependencyResolver.checkEnableRequirements(mod: mod, allMods: mods)
    }

    func performEnableMod(_ mod: Mod) {
        do {
            let previousFolder = mod.installationFolder
            try ModManagementService.enableMod(mod, settings: settings)
            finishMove(of: mod, from: previousFolder)
            DependencyResolver.resolveAll(mods: mods)
            syncActiveModpackEntry(mod: mod, isEnabled: true)
            if let warning = DependencyResolver.warning(for: mod) {
                showToast(warning.message, type: .warning)
            } else {
                showToast("\(mod.manifest.name) enabled", type: .success)
            }
            SoundService.play(.click)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func performDisableMod(_ mod: Mod) {
        do {
            let previousFolder = mod.installationFolder
            try ModManagementService.disableMod(mod, settings: settings)
            finishMove(of: mod, from: previousFolder)
            DependencyResolver.resolveAll(mods: mods)
            syncActiveModpackEntry(mod: mod, isEnabled: false)
            showToast("\(mod.manifest.name) disabled", type: .info)
            SoundService.play(.click)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Keeps the active modpack in sync when a mod is toggled from the Mods tab
    private func syncActiveModpackEntry(mod: Mod, isEnabled: Bool) {
        guard let activeID = activeModpackID,
              let idx = modpacks.firstIndex(where: { $0.id == activeID }) else { return }

        modpacks[idx].entries = ModpackService.resolvedEntries(modpacks[idx].entries, mods: mods)
        Self.updateEntry(in: &modpacks[idx], mod: mod, enabled: isEnabled)
        persistModpacks()
    }

    private static func updateEntry(in profile: inout Modpack, mod: Mod, enabled: Bool) {
        let existing = profile.entries.firstIndex {
            $0.uniqueID.caseInsensitiveCompare(mod.id) == .orderedSame
        }
        let entry = ModpackEntry(mod: mod, isEnabled: enabled, nexusFileID: existing.flatMap {
            profile.entries[$0].nexusFileID
        })
        if let existing {
            profile.entries[existing] = entry
        } else {
            profile.entries.append(entry)
        }
        profile.updatedAt = Date()
    }

    enum ImportDestination {
        case current
        case profile(UUID)
        case newProfile(String)
    }

    // MARK: - Import

    func importMods(from urls: [URL]) {
        Task { await importFiles(from: urls) }
    }

    /// Importers borrow their source URLs. The owner can remove a downloaded archive after
    /// awaiting this result. Serializing requests also lets each see the previous install.
    @discardableResult
    func importFiles(from urls: [URL], to destination: ImportDestination = .current) async -> ImportResult {
        let previous = lastImportTask
        let applying = profileApplication
        let library = settings.gamePath
        let task = Task {
            _ = await previous?.value
            _ = await applying?.value
            guard settings.gamePath == library else {
                return ImportResult(mods: [], failures: [ImportFailure(name: "Game folder", reason: "The selected game folder changed.")])
            }
            return await performImport(from: urls, to: destination)
        }
        lastImportTask = task
        outstandingImports += 1
        isImporting = true
        isLoading = true
        let result = await task.value
        outstandingImports -= 1
        if outstandingImports == 0 {
            lastImportTask = nil
            isImporting = false
            isLoading = false
        }
        if !result.mods.isEmpty {
            showToast("Imported \(result.mods.count) mod\(result.mods.count == 1 ? "" : "s")", type: .success)
            SoundService.play(.bigSelect)
        }
        if let first = result.failures.first {
            if result.mods.isEmpty {
                errorMessage = first.reason
            } else {
                let names = result.failures.prefix(3).map(\.name).joined(separator: ", ")
                showToast("Failed to import \(names): \(first.reason)", type: .warning)
            }
        }
        return result
    }

    func installReceivedArchive(_ url: URL, profile: ShareableModpack?) async -> ImportResult {
        let library = settings.forFileOperations()
        let result = await importFiles(from: [url])
        guard result.failures.isEmpty, !result.mods.isEmpty, let profile else { return result }
        let sameLibrary = settings.gamePath == library.gamePath
        var profiles = sameLibrary ? modpacks : ModpackService.loadModpacks(settings: library)
        guard !profiles.contains(where: { $0.name == profile.name }) else { return result }
        profiles.append(profile.toModpack())
        do {
            try ModpackService.saveModpacks(profiles, settings: library)
            if sameLibrary { modpacks = profiles }
            return result
        } catch {
            return ImportResult(mods: result.mods, failures: [ImportFailure(name: profile.name, reason: error.localizedDescription)])
        }
    }

    private func performImport(from urls: [URL], to destination: ImportDestination) async -> ImportResult {
        let targetID: UUID?
        let enableNewMods: Bool
        switch destination {
        case .current:
            targetID = activeModpackID
            enableNewMods = true
        case .profile(let id):
            guard modpacks.contains(where: { $0.id == id }) else {
                return ImportResult(mods: [], failures: [ImportFailure(name: "Profile", reason: "The selected profile no longer exists.")])
            }
            targetID = id
            enableNewMods = id == activeModpackID
        case .newProfile:
            targetID = nil
            enableNewMods = false
        }

        let library = settings.gamePath
        let librarySettings = settings.forFileOperations()
        var imported: [Mod] = []
        var failures: [ImportFailure] = []
        var existing = mods
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let snapshot = existing
                let result = try await Task.detached(priority: .userInitiated) {
                    try ModManagementService.importMod(from: url, settings: librarySettings, existingMods: snapshot, enableNewMods: enableNewMods)
                }.value
                for mod in result.mods {
                    existing.removeAll { $0.folderURL.standardizedFileURL.path == mod.folderURL.standardizedFileURL.path }
                    existing.append(mod)
                    imported.append(mod)
                }
                failures.append(contentsOf: result.failures)
            } catch {
                failures.append(ImportFailure(name: url.lastPathComponent, reason: error.localizedDescription))
            }
        }

        guard !imported.isEmpty else { return ImportResult(mods: [], failures: failures) }
        // If Settings switched libraries mid-import, save membership in the originating one.
        let sameLibrary = settings.gamePath == library
        if sameLibrary {
            for mod in imported {
                mods.removeAll { $0.folderURL.standardizedFileURL.path == mod.folderURL.standardizedFileURL.path }
                mods.append(mod)
            }
            mods.sort { $0.manifest.name.localizedCaseInsensitiveCompare($1.manifest.name) == .orderedAscending }
            DependencyResolver.resolveAll(mods: mods)
        }
        var profiles = sameLibrary ? modpacks : ModpackService.loadModpacks(settings: librarySettings)
        if case .newProfile(let name) = destination {
            var profile = ModpackService.createModpack(name: name, description: "Created from NXM download", from: imported)
            for i in profile.entries.indices { profile.entries[i].isEnabled = true }
            profiles.append(profile)
        } else if let id = targetID, let index = profiles.firstIndex(where: { $0.id == id }) {
            profiles[index].entries = ModpackService.resolvedEntries(profiles[index].entries, mods: existing)
            for mod in imported {
                let enabled = enableNewMods ? mod.isEnabled : true
                Self.updateEntry(in: &profiles[index], mod: mod, enabled: enabled)
            }
        } else {
            if targetID != nil {
                failures.append(ImportFailure(name: "Profile", reason: "The selected profile was removed during installation."))
            }
            return ImportResult(mods: imported, failures: failures)
        }
        do {
            try ModpackService.saveModpacks(profiles, settings: librarySettings)
            if sameLibrary { modpacks = profiles }
        } catch {
            failures.append(ImportFailure(name: "Profile", reason: error.localizedDescription))
        }
        return ImportResult(mods: imported, failures: failures)
    }

    // MARK: - Soft Delete (with Undo)

    func softDeleteMod(_ mod: Mod) {
        softDeleteMods([mod])
    }

    func softDeleteMods(_ modsToDelete: [Mod]) {
        let installedBeforeDeletion = mods
        let deletionID = UUID()
        var originalURLs: [URL] = []
        var wasEnabled: [Bool] = []
        var stagingURLs: [URL] = []
        var deletedMods: [Mod] = []

        for mod in modsToDelete where !mod.isBuiltIn {
            do {
                let stagingURL = try ModManagementService.trashMod(mod, settings: settings)
                originalURLs.append(mod.folderURL)
                wasEnabled.append(mod.isEnabled)
                stagingURLs.append(stagingURL)
                deletedMods.append(mod)

                // Drop only the trashed on-disk instance; a same-ID duplicate copy
                // (a supported state) at a different path must survive.
                mods.removeAll { $0.folderURL.standardizedFileURL.path == mod.folderURL.standardizedFileURL.path }
                if selectedModFolder == mod.installationFolder { selectedModFolder = nil }
            } catch {
                errorMessage = error.localizedDescription
            }
        }

        guard !deletedMods.isEmpty else { return }

        // Profiles refer to SMAPI IDs. A surviving copy still satisfies the entry.
        let remainingIDs = Set(mods.map { $0.id.lowercased() })
        let removedIDs = Set(deletedMods.map { $0.id.lowercased() }).subtracting(remainingIDs)
        var removedEntries: [(modpackID: UUID, entry: ModpackEntry)] = []
        if !removedIDs.isEmpty {
            for i in modpacks.indices {
                let entries = ModpackService.resolvedEntries(modpacks[i].entries, mods: installedBeforeDeletion)
                let removed = entries.filter { removedIDs.contains($0.uniqueID.lowercased()) }
                guard !removed.isEmpty else { continue }
                let profileID = modpacks[i].id
                removedEntries.append(contentsOf: removed.map { (profileID, $0) })
                modpacks[i].entries = entries.filter { !removedIDs.contains($0.uniqueID.lowercased()) }
                modpacks[i].updatedAt = Date()
            }
            if !removedEntries.isEmpty { persistModpacks() }
        }
        DependencyResolver.resolveAll(mods: mods)

        let pending = PendingDeletion(
            id: deletionID,
            mods: deletedMods,
            originalURLs: originalURLs,
            wasEnabled: wasEnabled,
            stagingURLs: stagingURLs,
            removedEntries: removedEntries
        )
        pendingDeletions.append(pending)

        let modNames = deletedMods.count == 1
            ? deletedMods[0].manifest.name
            : "\(deletedMods.count) mods"

        showToast("\(modNames) deleted", type: .warning) { [weak self] in
            self?.undoDelete(id: deletionID)
        }
        SoundService.play(.warning)

        // Finalize when toast expires
        Task {
            try? await Task.sleep(for: .seconds(6.0))
            finalizeDeletion(id: deletionID)
        }
    }

    func undoDelete(id: UUID) {
        guard let pendingIndex = pendingDeletions.firstIndex(where: { $0.id == id }) else { return }
        let pending = pendingDeletions[pendingIndex]
        var restoredMods: [Mod] = []
        var restoreErrors: [String] = []

        for i in pending.mods.indices {
            let mod = pending.mods[i]
            let targetURL = pending.originalURLs[i]

            do {
                let restoredURL = try ModManagementService.restoreFromTrash(stagingURL: pending.stagingURLs[i], to: targetURL, settings: settings)
                mod.folderURL = restoredURL
                mod.folderName = restoredURL.lastPathComponent
                mod.isEnabled = pending.wasEnabled[i]
                mods.removeAll { $0.folderURL.standardizedFileURL.path == restoredURL.standardizedFileURL.path }
                mods.append(mod)
                restoredMods.append(mod)
            } catch {
                restoreErrors.append("Failed to restore \(mod.manifest.name): \(error.localizedDescription) Recovery folder: \(pending.stagingURLs[i].path(percentEncoded: false))")
            }
        }

        mods.sort { $0.manifest.name.localizedCaseInsensitiveCompare($1.manifest.name) == .orderedAscending }
        DependencyResolver.resolveAll(mods: mods)

        // Restore the modpack membership that softDeleteMods stripped, guarding
        // against modpacks that no longer exist and against re-adding duplicates.
        var modpacksChanged = false
        let restoredIDs = Set(restoredMods.map { $0.id.lowercased() })
        for removed in pending.removedEntries where restoredIDs.contains(removed.entry.uniqueID.lowercased()) {
            guard let idx = modpacks.firstIndex(where: { $0.id == removed.modpackID }) else { continue }
            if !modpacks[idx].entries.contains(where: { $0.uniqueID.caseInsensitiveCompare(removed.entry.uniqueID) == .orderedSame }) {
                modpacks[idx].entries.append(removed.entry)
                modpacks[idx].updatedAt = Date()
                modpacksChanged = true
            }
        }
        if modpacksChanged {
            persistModpacks()
        }

        pendingDeletions.remove(at: pendingIndex)

        if !restoreErrors.isEmpty { errorMessage = restoreErrors.joined(separator: "\n") }
        guard !restoredMods.isEmpty else { return }
        let restoredName = restoredMods.count == 1
            ? restoredMods[0].manifest.name
            : "\(restoredMods.count) mods"
        showToast("Restored \(restoredName)", type: .success)
        SoundService.play(.click)
    }

    func finalizeDeletion(id: UUID) {
        guard let pendingIndex = pendingDeletions.firstIndex(where: { $0.id == id }) else { return }
        let pending = pendingDeletions[pendingIndex]
        ModManagementService.emptyTrash(stagingURLs: pending.stagingURLs)
        pendingDeletions.remove(at: pendingIndex)
    }

    // MARK: - Batch Operations

    func batchEnableMods(_ folders: Set<URL>) {
        var enabledMods: [Mod] = []
        var failedCount = 0
        for mod in editableMods(at: folders) where !mod.isEnabled {
            do {
                let previousFolder = mod.installationFolder
                try ModManagementService.enableMod(mod, settings: settings)
                finishMove(of: mod, from: previousFolder)
                syncActiveModpackEntry(mod: mod, isEnabled: true)
                enabledMods.append(mod)
            } catch { failedCount += 1 }
        }
        DependencyResolver.resolveAll(mods: mods)
        if failedCount > 0 {
            showToast("\(failedCount) mod\(failedCount == 1 ? "" : "s") failed to enable", type: .warning)
        } else if let warning = enabledMods.compactMap({ DependencyResolver.warning(for: $0) }).first {
            showToast(warning.message, type: .warning)
        } else if !enabledMods.isEmpty {
            showToast("\(enabledMods.count) mod\(enabledMods.count == 1 ? "" : "s") enabled", type: .success)
            SoundService.play(.bigSelect)
        }
    }

    func batchDisableMods(_ folders: Set<URL>) {
        var disabledCount = 0
        var failedCount = 0
        for mod in editableMods(at: folders) where mod.isEnabled {
            do {
                let previousFolder = mod.installationFolder
                try ModManagementService.disableMod(mod, settings: settings)
                finishMove(of: mod, from: previousFolder)
                // Sync only after the disk move succeeds, mirroring batchEnableMods,
                // so a failed move can't leave the profile recording a wrong state.
                syncActiveModpackEntry(mod: mod, isEnabled: false)
                disabledCount += 1
            } catch { failedCount += 1 }
        }
        DependencyResolver.resolveAll(mods: mods)
        if failedCount > 0 {
            showToast("\(failedCount) mod\(failedCount == 1 ? "" : "s") failed to disable", type: .warning)
        } else if disabledCount > 0 {
            showToast("\(disabledCount) mod\(disabledCount == 1 ? "" : "s") disabled", type: .info)
            SoundService.play(.bigSelect)
        }
    }

}
