import Foundation
import XCTest
@testable import StardewModManager

final class ModpackEmblemTests: StardewTestCase {
    @MainActor
    func testCreateEditAndReloadEmblem() throws {
        let app = AppState(settings: settings)
        app.createModpackFromCurrentState(name: "Farm", description: "", emblem: .chicken)
        let profile = try XCTUnwrap(app.modpacks.first)
        XCTAssertEqual(profile.emblem, .chicken)
        app.activeModpackID = profile.id
        app.setModpackEmblem(.wateringCan, for: profile)
        app.renameModpack(profile, to: "River Farm")

        let reopened = AppState(settings: settings)
        reopened.loadModpacks()
        XCTAssertEqual(reopened.activeModpack?.name, "River Farm")
        XCTAssertEqual(reopened.activeModpack?.emblem, .wateringCan)
    }

    func testEmblemSurvivesEachExchangeFormat() throws {
        let pack = ModpackService.createModpack(name: "Test", description: "", from: [], emblem: .wateringCan)
        let json = tempDir.appending(path: "farm.json")
        try ModpackService.exportAsJSON(pack, to: json)
        XCTAssertEqual(try ModpackService.importFromJSON(at: json).emblem, .wateringCan)

        let zip = tempDir.appending(path: "farm.zip")
        try ModpackService.exportAsZIP(pack, mods: [], settings: settings, to: zip)
        XCTAssertEqual(try ModpackService.importFromZIP(at: zip, settings: settings).0.emblem, .wateringCan)

        let shared = try ShareableModpack.from(pack).toJSON()
        XCTAssertEqual(try ShareableModpack.fromJSON(shared).toModpack().emblem, .wateringCan)
    }

    func testMissingAndUnknownEmblemsKeepProfilesReadable() throws {
        var profile = makeModpack(entries: [])
        try ModpackService.saveModpacks([profile], settings: settings)
        let stored = try Data(contentsOf: settings.modpacksDirectoryURL.appending(path: "modpacks.json"))
        let objects = try XCTUnwrap(JSONSerialization.jsonObject(with: stored) as? [[String: Any]])
        XCTAssertNil(objects.first?["emblemID"])
        XCTAssertEqual(ModpackService.loadModpacks(settings: settings).first?.emblem, .strawberry)
        let legacyShared = try ShareableModpack.from(profile).toJSON()
        XCTAssertEqual(try ShareableModpack.fromJSON(legacyShared).toModpack().emblem, .strawberry)

        profile.emblemID = "future-emblem"
        try ModpackService.saveModpacks([profile], settings: settings)
        let loaded = try XCTUnwrap(ModpackService.loadModpacks(settings: settings).first)
        XCTAssertEqual(loaded.emblem, .strawberry)
        XCTAssertEqual(ShareableModpack.from(loaded).toModpack().emblemID, "future-emblem")
    }
}
