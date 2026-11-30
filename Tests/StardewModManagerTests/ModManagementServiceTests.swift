import Foundation
import XCTest
@testable import StardewModManager

/// SUITE 1 — the destructive filesystem paths in `ModManagementService`
/// (the Phase 2 data-loss fixes). Everything runs inside a per-test temp dir.
final class ModManagementServiceTests: StardewTestCase {

    // MARK: - enable/disable round-trip (subfolder mirroring + nested content)

    /// A mod that lives under a subfolder, with nested content inside its own
    /// folder, survives a disabled -> enabled -> disabled round-trip: the manifest
    /// and nested files are intact, the relative subfolder is mirrored across the
    /// Mods / Mods_Disabled boundary, and empty ancestor folders are cleaned up.
    func testEnableDisableRoundTripPreservesManifestAndNestedContent() throws {
        let mod = try installMod(
            baseDir: disabledDir,
            folderName: "CoolMod",
            uniqueID: "cool.mod",
            name: "Cool Mod",
            isEnabled: false,
            subfolder: "Gameplay",
            extraFiles: ["assets/data.json": "NESTED"]
        )

        // Enable: Mods_Disabled/Gameplay/CoolMod -> Mods/Gameplay/CoolMod
        try ModManagementService.enableMod(mod, settings: settings)

        let enabledFolder = modsDir.appending(path: "Gameplay/CoolMod")
        XCTAssertTrue(mod.isEnabled)
        XCTAssertEqual(mod.folderURL.path(percentEncoded: false), enabledFolder.path(percentEncoded: false))
        XCTAssertEqual(mod.subfolder, "Gameplay")
        XCTAssertEqual(parsedUniqueID(at: enabledFolder), "cool.mod")
        XCTAssertEqual(read(enabledFolder.appending(path: "assets/data.json")), "NESTED")
        // Source subfolder was emptied and swept, but the base dir remains.
        XCTAssertFalse(exists(disabledDir.appending(path: "Gameplay")))
        XCTAssertTrue(exists(disabledDir))

        // Disable again: back to Mods_Disabled/Gameplay/CoolMod
        try ModManagementService.disableMod(mod, settings: settings)

        let disabledFolder = disabledDir.appending(path: "Gameplay/CoolMod")
        XCTAssertFalse(mod.isEnabled)
        XCTAssertEqual(mod.folderURL.path(percentEncoded: false), disabledFolder.path(percentEncoded: false))
        XCTAssertEqual(parsedUniqueID(at: disabledFolder), "cool.mod")
        XCTAssertEqual(read(disabledFolder.appending(path: "assets/data.json")), "NESTED")
        XCTAssertFalse(exists(modsDir.appending(path: "Gameplay")))
        XCTAssertTrue(exists(modsDir))
    }

    // MARK: - collisionSafeDestination: SAME uniqueID (Phase 2b)

    /// Enabling a mod into a slot already occupied by a folder with the SAME
    /// uniqueID must not destroy the occupant's user config. The occupant is moved
    /// aside until the move succeeds and its
    /// config.json is carried forward onto the moved-in copy.
    func testEnableOntoSameIDOccupantPreservesConfig() throws {
        // Incoming copy in Mods_Disabled — ships NO config of its own, but has a
        // marker file so we can prove the moved-in folder is the incoming one.
        let incoming = try installMod(
            baseDir: disabledDir,
            folderName: "CoolMod",
            uniqueID: "cool.mod",
            isEnabled: false,
            extraFiles: ["incoming-marker.txt": "INCOMING"]
        )
        // Occupant already sitting in Mods with the SAME uniqueID and a user config.
        try installMod(
            baseDir: modsDir,
            folderName: "CoolMod",
            uniqueID: "cool.mod",
            isEnabled: true,
            extraFiles: ["config.json": "OCCUPANT_CONFIG"]
        )

        try ModManagementService.enableMod(incoming, settings: settings)

        let dest = modsDir.appending(path: "CoolMod")
        XCTAssertTrue(exists(dest))
        // The incoming copy landed here (its marker survived the move)...
        XCTAssertEqual(read(dest.appending(path: "incoming-marker.txt")), "INCOMING")
        // ...and the occupant's config was preserved onto it rather than destroyed.
        // This is the data-loss guard: a naive overwrite would have lost this file.
        XCTAssertEqual(read(dest.appending(path: "config.json")), "OCCUPANT_CONFIG")
        XCTAssertEqual(parsedUniqueID(at: dest), "cool.mod")
        XCTAssertFalse(exists(disabledDir.appending(path: "CoolMod")))
        XCTAssertTrue(incoming.isEnabled)
    }

    // MARK: - collisionSafeDestination: DIFFERENT uniqueID (Phase 2b)

    /// Enabling a mod into a slot occupied by a DIFFERENT mod (different uniqueID)
    /// must never touch the occupant — the incoming copy gets a numbered
    /// "Name 2" folder instead.
    func testEnableOntoDifferentIDOccupantUsesNumberedFolder() throws {
        let incoming = try installMod(
            baseDir: disabledDir,
            folderName: "Shared",
            uniqueID: "incoming.mod",
            isEnabled: false,
            extraFiles: ["incoming-marker.txt": "INCOMING"]
        )
        try installMod(
            baseDir: modsDir,
            folderName: "Shared",
            uniqueID: "occupant.mod",
            isEnabled: true,
            extraFiles: ["occupant-marker.txt": "OCCUPANT"]
        )

        try ModManagementService.enableMod(incoming, settings: settings)

        // Occupant untouched.
        let occupantFolder = modsDir.appending(path: "Shared")
        XCTAssertTrue(exists(occupantFolder))
        XCTAssertEqual(parsedUniqueID(at: occupantFolder), "occupant.mod")
        XCTAssertEqual(read(occupantFolder.appending(path: "occupant-marker.txt")), "OCCUPANT")

        // Incoming placed in a numbered sibling.
        let numbered = modsDir.appending(path: "Shared 2")
        XCTAssertTrue(exists(numbered))
        XCTAssertEqual(parsedUniqueID(at: numbered), "incoming.mod")
        XCTAssertEqual(read(numbered.appending(path: "incoming-marker.txt")), "INCOMING")

        XCTAssertFalse(exists(disabledDir.appending(path: "Shared")))
        XCTAssertEqual(incoming.folderName, "Shared 2")
        XCTAssertEqual(incoming.folderURL.path(percentEncoded: false), numbered.path(percentEncoded: false))
        XCTAssertTrue(incoming.isEnabled)
    }

    // MARK: - removeEmptyAncestors base-dir guard (Phase 2d)

    /// Disabling (and re-enabling) the only root-level mod must never rmdir the
    /// base Mods / Mods_Disabled directories, even though they become empty.
    func testDisablingOnlyRootModDoesNotRemoveBaseDirectories() throws {
        let mod = try installMod(
            baseDir: modsDir,
            folderName: "OnlyMod",
            uniqueID: "only.mod",
            isEnabled: true
        )

        try ModManagementService.disableMod(mod, settings: settings)
        // Mods became empty but must still exist; the mod is now in Mods_Disabled.
        XCTAssertTrue(exists(modsDir), "base Mods directory must not be rmdir'd")
        XCTAssertTrue(exists(disabledDir))
        XCTAssertTrue(exists(disabledDir.appending(path: "OnlyMod")))
        XCTAssertFalse(exists(modsDir.appending(path: "OnlyMod")))

        try ModManagementService.enableMod(mod, settings: settings)
        // Mods_Disabled became empty but must still exist.
        XCTAssertTrue(exists(disabledDir), "base Mods_Disabled directory must not be rmdir'd")
        XCTAssertTrue(exists(modsDir))
        XCTAssertTrue(exists(modsDir.appending(path: "OnlyMod")))
        XCTAssertFalse(exists(disabledDir.appending(path: "OnlyMod")))
    }

    // MARK: - delete/trash a single instance (Phase 2c)

    /// Trashing one folder of a mod that has two on-disk copies sharing a uniqueID
    /// (one enabled, one disabled) removes only that folder and leaves the sibling
    /// on disk. The trashed folder is recoverable in trash staging.
    func testTrashingOneInstanceLeavesSiblingOnDisk() throws {
        let enabledCopy = try installMod(
            baseDir: modsDir,
            folderName: "Dup",
            uniqueID: "dup.mod",
            isEnabled: true
        )
        try installMod(
            baseDir: disabledDir,
            folderName: "Dup",
            uniqueID: "dup.mod",
            isEnabled: false
        )

        let staged = try ModManagementService.trashMod(enabledCopy, settings: settings)
        defer { ModManagementService.emptyTrash(stagingURLs: [staged]) }

        // Trashed folder gone from its original location...
        XCTAssertFalse(exists(modsDir.appending(path: "Dup")))
        // ...the other same-ID copy is untouched...
        XCTAssertTrue(exists(disabledDir.appending(path: "Dup")))
        XCTAssertEqual(parsedUniqueID(at: disabledDir.appending(path: "Dup")), "dup.mod")
        // ...and the trashed copy is recoverable in staging (not hard-deleted).
        XCTAssertTrue(exists(staged))
        XCTAssertEqual(parsedUniqueID(at: staged), "dup.mod")
    }

    /// The same single-instance guarantee for a hard delete: removing one folder
    /// leaves the sibling copy on disk.
    func testDeletingOneInstanceLeavesSiblingOnDisk() throws {
        let disabledCopy = try installMod(
            baseDir: disabledDir,
            folderName: "Dup",
            uniqueID: "dup.mod",
            isEnabled: false
        )
        try installMod(
            baseDir: modsDir,
            folderName: "Dup",
            uniqueID: "dup.mod",
            isEnabled: true
        )

        try ModManagementService.deleteMod(disabledCopy, settings: settings)

        XCTAssertFalse(exists(disabledDir.appending(path: "Dup")))
        XCTAssertTrue(exists(modsDir.appending(path: "Dup")))
    }
    func testLooseLibraryManifestsAreIgnoredWhileNestedModsRemainUsable() throws {
        for root in [modsDir, disabledDir] {
            try writeManifest(in: root, uniqueID: "loose.mod", name: "Loose")
        }
        let nested = try installMod(baseDir: modsDir, folderName: "Nested", uniqueID: "nested.mod", isEnabled: true, subfolder: "Crops")
        let discovered = ModDiscoveryService.discoverMods(settings: settings)
        XCTAssertEqual(discovered.map(\.id), [nested.id])
        XCTAssertEqual(discovered.first?.subfolder, "Crops")
        let archiveFolder = try installMod(baseDir: tempDir, folderName: "Download", uniqueID: "loose.mod", isEnabled: true)
        XCTAssertEqual(ModFolderScanner.findModFolders(in: archiveFolder.folderURL), [archiveFolder.folderURL])

        for root in [modsDir, disabledDir] {
            let manifest = try XCTUnwrap(ManifestParser.parse(at: root.appending(path: "manifest.json")))
            let stale = Mod(manifest: manifest, folderName: root.lastPathComponent, folderURL: root, isEnabled: root == modsDir)
            XCTAssertThrowsError(try ModManagementService.enableMod(stale, settings: settings))
            XCTAssertThrowsError(try ModManagementService.disableMod(stale, settings: settings))
            XCTAssertThrowsError(try ModManagementService.deleteMod(stale, settings: settings))
            XCTAssertThrowsError(try ModManagementService.trashMod(stale, settings: settings))
            XCTAssertThrowsError(try ModManagementService.importMod(from: root, settings: settings))
            XCTAssertThrowsError(try ModManagementService.importMod(from: archiveFolder.folderURL, settings: settings, existingMods: [stale]))
            XCTAssertTrue(exists(nested.folderURL))
            XCTAssertTrue(exists(root.appending(path: "manifest.json")))
        }

        let original = nested.folderURL
        let staged = try ModManagementService.trashMod(nested, settings: settings)
        defer { ModManagementService.emptyTrash(stagingURLs: [staged]) }
        XCTAssertThrowsError(try ModManagementService.restoreFromTrash(stagingURL: staged, to: modsDir, settings: settings))
        XCTAssertTrue(exists(staged))
        try ModManagementService.restoreFromTrash(stagingURL: staged, to: original, settings: settings)
        XCTAssertTrue(exists(original))
    }

    func testNestedMovePreservesLegacySettingsAndKeepsConflictingConfigurations() throws {
        let flat = try installMod(baseDir: modsDir, folderName: "Test", uniqueID: "test.mod", isEnabled: true, extraFiles: ["config.json": "custom"])
        let nested = try installMod(baseDir: disabledDir, folderName: "Test", uniqueID: "test.mod", isEnabled: false, subfolder: "Group")
        try ModManagementService.enableMod(nested, settings: settings)
        XCTAssertFalse(exists(flat.folderURL))
        XCTAssertEqual(read(nested.folderURL.appending(path: "config.json")), "custom")

        let otherFlat = try installMod(baseDir: disabledDir, folderName: "Test", uniqueID: "test.mod", isEnabled: false, extraFiles: ["config.json": "other"])
        try ModManagementService.disableMod(nested, settings: settings)
        XCTAssertFalse(exists(otherFlat.folderURL))
        XCTAssertEqual(read(nested.folderURL.appending(path: "config.json")), "custom")
        XCTAssertEqual(read(nested.folderURL.appending(path: "config.previous.json")), "other")

        let update = try installMod(baseDir: tempDir, folderName: "Update", uniqueID: "test.mod", isEnabled: true)
        let updated = try ModManagementService.importMod(from: update.folderURL, settings: settings, existingMods: [nested])
        let location = try XCTUnwrap(updated.mods.first?.folderURL)
        XCTAssertEqual(read(location.appending(path: "config.json")), "custom")
        XCTAssertEqual(read(location.appending(path: "config.previous.json")), "other")
    }

    func testFailedNestedMoveLeavesBothDestinationCopiesIntact() throws {
        let incoming = try installMod(baseDir: disabledDir, folderName: "Game", uniqueID: "game.mod", isEnabled: false, subfolder: "Group")
        let flat = try installMod(baseDir: modsDir, folderName: "Game", uniqueID: "game.mod", isEnabled: true, extraFiles: ["config.json": "flat settings"])
        let occupant = try installMod(baseDir: modsDir, folderName: "Game", uniqueID: "game.mod", isEnabled: true, subfolder: "Group", extraFiles: ["config.json": "nested settings"])
        try FileManager.default.removeItem(at: incoming.folderURL)
        XCTAssertThrowsError(try ModManagementService.enableMod(incoming, settings: settings))
        XCTAssertEqual(read(flat.folderURL.appending(path: "config.json")), "flat settings")
        XCTAssertEqual(read(occupant.folderURL.appending(path: "config.json")), "nested settings")
    }

    func testInactiveProfileImportsNewModsDisabledAndKeepsAnExistingModsState() throws {
        let download = try installMod(baseDir: tempDir, folderName: "Download", uniqueID: "test.mod", isEnabled: true)
        let result = try ModManagementService.importMod(from: download.folderURL, settings: settings, enableNewMods: false)
        let imported = try XCTUnwrap(result.mods.first)
        XCTAssertFalse(imported.isEnabled)
        XCTAssertTrue(exists(disabledDir.appending(path: "Download/manifest.json")))
        XCTAssertFalse(exists(modsDir.appending(path: "Download")))

        try ModManagementService.enableMod(imported, settings: settings)
        let updated = try ModManagementService.importMod(from: download.folderURL, settings: settings, existingMods: [imported], enableNewMods: false)
        XCTAssertEqual(updated.mods.first?.isEnabled, true)
        XCTAssertTrue(exists(modsDir.appending(path: "Download/manifest.json")))
    }

    @MainActor
    func testFilteredSelectionDeletesOnlyTheVisibleCopy() throws {
        let active = try installMod(baseDir: modsDir, folderName: "Example", uniqueID: "test.example", isEnabled: true)
        let disabled = try installMod(baseDir: disabledDir, folderName: "Example", uniqueID: "test.example", isEnabled: false)
        let state = AppState(settings: settings)
        state.mods = [active, disabled]
        state.filterMode = .disabled
        state.selectedModFolder = disabled.installationFolder
        XCTAssertTrue(state.selectedMod === disabled)

        // Changing the filter must exclude previously selected, now-hidden rows.
        let selected = state.editableMods(at: [disabled.installationFolder, active.installationFolder])
        XCTAssertEqual(selected.map(\.installationFolder), [disabled.installationFolder])
        state.softDeleteMods(selected)
        let deletion = try XCTUnwrap(state.pendingDeletions.first)
        defer { state.finalizeDeletion(id: deletion.id) }
        XCTAssertEqual(deletion.mods.count, 1)
        XCTAssertNil(state.selectedModFolder)
        XCTAssertTrue(exists(active.folderURL))
        XCTAssertFalse(exists(disabled.folderURL))
    }

    @MainActor
    func testBatchActionsAndInspectorFollowOnlyTheSelectedFolder() throws {
        let first = try installMod(baseDir: modsDir, folderName: "First", uniqueID: "test.duplicate", isEnabled: true)
        let second = try installMod(baseDir: modsDir, folderName: "Second Copy", uniqueID: "test.duplicate", isEnabled: true)
        let state = AppState(settings: settings)
        state.mods = [first, second]
        state.selectedModFolder = second.installationFolder
        state.batchDisableMods([second.installationFolder])
        XCTAssertTrue(first.isEnabled)
        XCTAssertFalse(second.isEnabled)
        XCTAssertTrue(exists(disabledDir.appending(path: "Second Copy")))
        XCTAssertTrue(state.selectedMod === second)

        state.loadMods()
        let reloaded = try XCTUnwrap(state.selectedMod)
        XCTAssertEqual(reloaded.folderName, "Second Copy")
        state.batchEnableMods([reloaded.installationFolder])
        XCTAssertTrue(reloaded.isEnabled)
        XCTAssertTrue(exists(modsDir.appending(path: "Second Copy")))
        XCTAssertTrue(state.selectedMod === reloaded)
    }

    @MainActor
    func testBuiltInModsCannotBeSelectedForBatchActionsOrRemovedByServices() throws {
        let builtIn = try installMod(baseDir: modsDir, folderName: "ConsoleCommands", uniqueID: "SMAPI.ConsoleCommands", isEnabled: true)
        let state = AppState(settings: settings)
        state.mods = [builtIn]
        XCTAssertTrue(state.editableMods(at: [builtIn.installationFolder]).isEmpty)
        state.softDeleteMods([builtIn])
        XCTAssertTrue(state.pendingDeletions.isEmpty)
        XCTAssertThrowsError(try ModManagementService.disableMod(builtIn, settings: settings))
        XCTAssertThrowsError(try ModManagementService.deleteMod(builtIn, settings: settings))
        XCTAssertThrowsError(try ModManagementService.trashMod(builtIn, settings: settings))
        XCTAssertTrue(exists(builtIn.folderURL))
    }

    @MainActor
    func testDeletingCopiesAndUndoPreserveCollectionMembership() throws {
        let active = try installMod(baseDir: modsDir, folderName: "A", uniqueID: "mod.a", isEnabled: true, updateKeys: ["Nexus:123"])
        let duplicate = try installMod(baseDir: disabledDir, folderName: "A", uniqueID: "mod.a", isEnabled: false, updateKeys: ["Nexus:123"])
        let sibling = try installMod(baseDir: modsDir, folderName: "B", uniqueID: "mod.b", isEnabled: true, updateKeys: ["Nexus:123"])
        let collection = ModpackEntry(uniqueID: "nexus:123", name: "Collection", version: nil, nexusModID: 123, nexusFileID: nil, isEnabled: true)
        let state = AppState(settings: settings)
        state.mods = [active, duplicate, sibling]
        state.modpacks = [makeModpack(entries: [collection])]
        state.softDeleteMod(duplicate)
        let firstDeletion = try XCTUnwrap(state.pendingDeletions.first)
        defer { state.finalizeDeletion(id: firstDeletion.id) }
        XCTAssertEqual(state.modpacks[0].entries, [collection])

        state.softDeleteMod(active)
        let lastDeletion = try XCTUnwrap(state.pendingDeletions.last)
        defer { state.finalizeDeletion(id: lastDeletion.id) }
        XCTAssertEqual(state.modpacks[0].entries.map(\.uniqueID), [sibling.id])
        state.undoDelete(id: lastDeletion.id)
        XCTAssertEqual(Set(state.modpacks[0].entries.map(\.uniqueID)), [active.id, sibling.id])
        XCTAssertTrue(exists(active.folderURL))
    }
}
