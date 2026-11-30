import Foundation
import XCTest
@testable import StardewModManager

final class ProfileInstallTests: StardewTestCase {
    @MainActor
    func testReplacingDuplicateLeavesOneVisibleMod() throws {
        let old = try installMod(baseDir: modsDir, folderName: "Example", uniqueID: "Example.Mod", isEnabled: true)
        let incoming = try installMod(baseDir: disabledDir, folderName: "Example", uniqueID: "Example.Mod", isEnabled: false)
        let app = AppState(settings: settings)
        app.mods = [old, incoming]
        app.performEnableMod(incoming)
        XCTAssertNil(app.errorMessage)
        XCTAssertEqual(app.mods.count, 1)
        XCTAssertTrue(app.mods.first === incoming)
    }

    @MainActor
    func testActiveProfileSurvivesRelaunchAndIsScopedToTheGameFolder() throws {
        let solo = makeModpack(name: "Solo", entries: [])
        try ModpackService.saveModpacks([solo], settings: settings)
        let first = AppState(settings: settings)
        first.loadMods()
        first.activeModpackID = solo.id

        let relaunched = AppState(settings: settings)
        relaunched.loadMods()
        XCTAssertEqual(relaunched.activeModpackID, solo.id)

        let originalPath = settings.gamePath
        let secondLibrary = tempDir.appending(path: "Second Library")
        try createGameDirectory(at: secondLibrary)
        try settings.selectGameFolder(secondLibrary)
        relaunched.loadMods()
        XCTAssertNil(relaunched.activeModpackID)
        settings.gamePath = originalPath
        relaunched.loadMods()
        XCTAssertEqual(relaunched.activeModpackID, solo.id)

        relaunched.deleteModpack(solo)
        XCTAssertNil(settings.savedActiveModpackID)
    }

    @MainActor
    func testInstallTargetsCurrentOrSelectedProfileWithoutEnablingOtherProfilesMods() async throws {
        let current = makeModpack(name: "Solo", entries: [])
        let target = makeModpack(name: "Co-op", entries: [])
        try ModpackService.saveModpacks([current, target], settings: settings)
        let app = AppState(settings: settings)
        app.loadMods()
        app.activeModpackID = current.id
        let sources = tempDir.appending(path: "Sources")

        let solo = try installMod(baseDir: sources, folderName: "Solo", uniqueID: "example.Solo", isEnabled: true)
        let coop = try installMod(baseDir: sources, folderName: "Coop", uniqueID: "example.Coop", isEnabled: true)
        let other = try installMod(baseDir: sources, folderName: "Other", uniqueID: "example.Other", isEnabled: true)
        let soloResult = await app.importFiles(from: [solo.folderURL])
        let coopResult = await app.importFiles(from: [coop.folderURL], to: .profile(target.id))
        let newResult = await app.importFiles(from: [other.folderURL], to: .newProfile("Weekend"))

        XCTAssertTrue(soloResult.failures.isEmpty)
        XCTAssertTrue(coopResult.failures.isEmpty)
        XCTAssertTrue(newResult.failures.isEmpty)
        let persisted = ModpackService.loadModpacks(settings: settings)
        XCTAssertEqual(persisted.first { $0.id == current.id }?.entries.filter(\.isEnabled).map(\.uniqueID), [solo.id])
        XCTAssertEqual(persisted.first { $0.id == target.id }?.entries.filter(\.isEnabled).map(\.uniqueID), [coop.id])
        XCTAssertEqual(persisted.first { $0.name == "Weekend" }?.entries.filter(\.isEnabled).map(\.uniqueID), [other.id])
        XCTAssertTrue(exists(modsDir.appending(path: "Solo")))
        XCTAssertTrue(exists(disabledDir.appending(path: "Coop")))
        XCTAssertTrue(exists(disabledDir.appending(path: "Other")))
        XCTAssertTrue(exists(solo.folderURL))
    }

    @MainActor
    func testReceivedFilesReturnVerifiedImportCountAndSaveProfileOnlyAfterSuccess() async throws {
        let original = try installMod(baseDir: modsDir, folderName: "Original", uniqueID: "example.Original", isEnabled: true)
        let incoming = try installMod(baseDir: tempDir.appending(path: "Sources"), folderName: "Incoming",
                                      uniqueID: "example.New", isEnabled: true)
        let profile = ShareableModpack.from(makeModpack(name: "Friend", entries: [ModpackEntry(mod: incoming, isEnabled: true)]))
        let app = AppState(settings: settings)
        app.loadMods()

        let failed = await app.installReceivedArchive(tempDir.appending(path: "missing.zip"), profile: profile)
        XCTAssertFalse(failed.failures.isEmpty)
        XCTAssertTrue(failed.mods.isEmpty)
        XCTAssertTrue(app.modpacks.isEmpty)

        let zip = try ModpackService.zipMods([incoming])
        defer { try? FileManager.default.removeItem(at: zip) }
        let received = await app.installReceivedArchive(zip, profile: profile)
        XCTAssertTrue(received.failures.isEmpty)
        XCTAssertEqual(received.mods.map(\.id), [incoming.id])
        XCTAssertEqual(Set(app.mods.map(\.id)), [original.id, incoming.id])
        XCTAssertTrue(exists(zip))
        XCTAssertEqual(ModpackService.loadModpacks(settings: settings).map(\.name), [profile.name])
    }

    @MainActor
    func testImportAndProfileSwitchAreAppliedInRequestOrder() async throws {
        let solo = makeModpack(name: "Solo", entries: [])
        let coop = makeModpack(name: "Co-op", entries: [])
        try ModpackService.saveModpacks([solo, coop], settings: settings)
        let app = AppState(settings: settings)
        app.loadMods()
        app.activeModpackID = solo.id
        let mod = try installMod(baseDir: tempDir.appending(path: "Sources"), folderName: "SoloMod",
                                 uniqueID: "example.Solo", isEnabled: true)
        let importing = Task { await app.importFiles(from: [mod.folderURL]) }
        let deadline = ContinuousClock.now + .seconds(5)
        while !app.isImporting && app.mods.isEmpty && ContinuousClock.now < deadline {
            await Task.yield()
        }
        let switched = await app.applyModpackAsync(coop)
        let result = await importing.value
        XCTAssertTrue(switched)
        XCTAssertTrue(result.failures.isEmpty)
        XCTAssertEqual(app.activeModpackID, coop.id)
        XCTAssertTrue(exists(disabledDir.appending(path: "SoloMod")))
        XCTAssertEqual(app.modpacks.first { $0.id == solo.id }?.entries.map(\.uniqueID), [mod.id])
    }

    @MainActor
    func testCancelledNexusDownloadsPreserveNextPicker() throws {
        let first = tempDir.appending(path: "one.zip")
        let second = tempDir.appending(path: "two.zip")
        try Data().write(to: first)
        try Data().write(to: second)
        let app = AppState(settings: settings)
        app.stageNexusDownload(first, names: ["One"])
        app.stageNexusDownload(second, names: ["Two"])
        XCTAssertEqual(app.nexusDownloads.first?.url, first)
        app.finishNexusPicker()
        XCTAssertFalse(exists(first))
        XCTAssertTrue(exists(second))
        XCTAssertEqual(app.nexusDownloads.first?.url, second)
        XCTAssertTrue(app.showModpackPicker)
        app.finishNexusPicker()
        XCTAssertFalse(exists(second))
        XCTAssertFalse(app.showModpackPicker)
    }
}
