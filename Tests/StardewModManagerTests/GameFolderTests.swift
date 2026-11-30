import XCTest
@testable import StardewModManager

final class GameFolderTests: StardewTestCase {
    func testFolderSelectionRejectsAnOrdinaryFolderAndResolvesGameBundle() throws {
        let originalPath = settings.gamePath
        let bundle = tempDir.appending(path: "Steam Library/Stardew Valley.app")
        let game = bundle.appending(path: "Contents/MacOS")
        try FileManager.default.createDirectory(at: game, withIntermediateDirectories: true)
        try Data().write(to: game.appending(path: "Stardew Valley.dll"))
        XCTAssertThrowsError(try settings.selectGameFolder(bundle))
        XCTAssertEqual(settings.gamePath, originalPath)

        try createGameDirectory(at: game)
        try settings.selectGameFolder(bundle)
        XCTAssertTrue(settings.isGamePathValid)
        XCTAssertEqual(settings.gamePath, game.path(percentEncoded: false))
        XCTAssertEqual(settings.modsDirectoryURL.path(percentEncoded: false), game.appending(path: "Mods").path(percentEncoded: false))
    }

    @MainActor
    func testInvalidSavedFolderRejectsImportsAndProfileCreation() async throws {
        let incoming = try installMod(baseDir: tempDir, folderName: "Incoming", uniqueID: "Example.Mod", isEnabled: true)
        let ordinaryFolder = tempDir.appending(path: "Selected Folder")
        try FileManager.default.createDirectory(at: ordinaryFolder, withIntermediateDirectories: true)
        settings.gamePath = ordinaryFolder.path(percentEncoded: false)
        let app = AppState(settings: settings)
        let result = await app.importFiles(from: [incoming.folderURL])
        XCTAssertTrue(result.mods.isEmpty)
        XCTAssertEqual(result.failures.count, 1)
        XCTAssertFalse(exists(modsDir))
        app.createModpackFromCurrentState(name: "Solo", description: "")
        XCTAssertNotNil(app.errorMessage)
        XCTAssertTrue(app.modpacks.isEmpty)
        XCTAssertFalse(exists(modpacksDir))
    }

    func testMissingGameFilesPreventChangesToAnExistingLibrary() throws {
        let mod = try installMod(baseDir: modsDir, folderName: "Keep", uniqueID: "Example.Keep", isEnabled: true)
        let profile = makeModpack(entries: [])
        try ModpackService.saveModpacks([profile], settings: settings)
        let json = modpacksDir.appending(path: "modpacks.json")
        let original = try Data(contentsOf: json)
        try FileManager.default.removeItem(at: tempDir.appending(path: "Stardew Valley.deps.json"))

        XCTAssertTrue(ModDiscoveryService.discoverMods(settings: settings).isEmpty)
        XCTAssertThrowsError(try ModManagementService.disableMod(mod, settings: settings))
        XCTAssertThrowsError(try ModManagementService.trashMod(mod, settings: settings))
        XCTAssertThrowsError(try ModpackService.applyModpack(profile, mods: [mod], settings: settings))
        XCTAssertThrowsError(try ModpackService.deleteModpack(profile, settings: settings))
        XCTAssertEqual(try Data(contentsOf: json), original)
        XCTAssertTrue(exists(mod.folderURL))
    }
}
