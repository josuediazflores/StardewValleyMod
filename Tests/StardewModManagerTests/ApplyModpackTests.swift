import Foundation
import XCTest
@testable import StardewModManager

/// SUITE 2 — `ModpackService.applyModpack` matching matrix (Phase 2f, 2g).
/// Mods are real on-disk folders so enable/disable perform genuine moves; the
/// assertions cover which mods end enabled / disabled / reported missing.
final class ApplyModpackTests: StardewTestCase {

    func testSwitchPreviewMatchesAppliedCopiesComponentsAndMissingMods() throws {
        let keep = try installMod(baseDir: modsDir, folderName: "Keep", uniqueID: "test.dup", isEnabled: true)
        let extra = try installMod(baseDir: modsDir, folderName: "Extra", uniqueID: "TEST.DUP", isEnabled: true)
        let older = try installMod(baseDir: disabledDir, folderName: "Older", uniqueID: "test.core", version: "1.9",
                                   isEnabled: false, updateKeys: ["Nexus:42"])
        let newest = try installMod(baseDir: disabledDir, folderName: "Newest", uniqueID: "test.core", version: "1.10",
                                    isEnabled: false, updateKeys: ["Nexus:42"])
        let optional = try installMod(baseDir: modsDir, folderName: "Optional", uniqueID: "test.optional",
                                      isEnabled: true, updateKeys: ["Nexus:42"])
        let other = try installMod(baseDir: modsDir, folderName: "Other", uniqueID: "test.other", isEnabled: true)
        let builtIn = try installMod(baseDir: modsDir, folderName: "Console", uniqueID: "SMAPI.ConsoleCommands", isEnabled: true)
        let listing = ModpackEntry(uniqueID: "", name: "Collection", version: nil, nexusModID: 42,
                                   nexusFileID: nil, isEnabled: true)
        let missing = ModpackEntry(uniqueID: "test.missing", name: "Missing Mod", version: nil, nexusModID: nil,
                                   nexusFileID: nil, isEnabled: true)
        let absentDisabled = ModpackEntry(uniqueID: "test.absent", name: "Missing Optional", version: nil,
                                          nexusModID: nil, nexusFileID: nil, isEnabled: false)
        let entries = [listing, ModpackEntry(mod: optional, isEnabled: false), ModpackEntry(mod: keep, isEnabled: true),
                       ModpackEntry(mod: builtIn, isEnabled: false), missing, absentDisabled]
        let mods = [keep, keep, extra, older, newest, optional, other, builtIn]

        let preview = ModpackService.plan(for: entries, mods: mods)
        let enabling = preview.moves.filter(\.enable).map(\.mod.manifest.name)
        let disabling = preview.moves.filter { !$0.enable }.map(\.mod.manifest.name)
        XCTAssertEqual(enabling, ["Newest"])
        XCTAssertEqual(disabling, ["Optional", "Extra", "Other"])
        XCTAssertEqual(preview.missing.map(\.name), ["Missing Mod"])
        XCTAssertEqual(preview.alreadyCorrect, 2)
        XCTAssertTrue(exists(disabledDir.appending(path: "Newest")))
        XCTAssertTrue(extra.isEnabled && optional.isEnabled && other.isEnabled && !newest.isEnabled)

        let applied = try ModpackService.applyModpack(makeModpack(entries: entries), mods: mods, settings: settings)
        XCTAssertTrue(applied.failures.isEmpty)
        XCTAssertEqual(applied.enabled, enabling)
        XCTAssertEqual(applied.disabled, disabling)
        XCTAssertEqual(applied.missing, preview.missing)
        XCTAssertTrue(keep.isEnabled && newest.isEnabled && builtIn.isEnabled && !older.isEnabled)
        let reloaded = ModpackService.plan(for: entries, mods: mods)
        XCTAssertTrue(reloaded.moves.isEmpty)
        XCTAssertEqual(reloaded.missing, preview.missing)
    }

    func testVanillaPreviewOnlyDisablesEnabledUserMods() throws {
        let on = try installMod(baseDir: modsDir, folderName: "On", uniqueID: "test.on", isEnabled: true)
        let off = try installMod(baseDir: disabledDir, folderName: "Off", uniqueID: "test.off", isEnabled: false)
        let builtIn = try installMod(baseDir: modsDir, folderName: "Console", uniqueID: "SMAPI.ConsoleCommands", isEnabled: true)
        let mods = [on, off, on, builtIn]
        let plan = ModpackService.plan(for: [], mods: mods)
        XCTAssertEqual(plan.moves.map(\.mod.folderName), ["On"])
        XCTAssertEqual(plan.moves.map(\.enable), [false])
        XCTAssertTrue(plan.missing.isEmpty)

        let applied = try ModpackService.apply(plan, settings: settings)
        XCTAssertEqual(applied.disabled, ["On"])
        XCTAssertTrue(applied.enabled.isEmpty && applied.failures.isEmpty)
        XCTAssertTrue(builtIn.isEnabled && !off.isEnabled)
        XCTAssertTrue(ModpackService.plan(for: [], mods: mods).moves.isEmpty)
    }

    // MARK: - Basic matrix: enable listed, disable unlisted, report missing

    func testApplyEnablesDisablesAndReportsMissing() throws {
        let modA = try installMod(baseDir: modsDir, folderName: "A", uniqueID: "mod.a", name: "Mod A", isEnabled: true)
        let modB = try installMod(baseDir: modsDir, folderName: "B", uniqueID: "mod.b", name: "Mod B", isEnabled: true)
        let modC = try installMod(baseDir: disabledDir, folderName: "C", uniqueID: "mod.c", name: "Mod C", isEnabled: false)

        // Profile wants A + C enabled and lists an uninstalled D. B is not in the profile.
        let modpack = makeModpack(entries: [
            ModpackEntry(uniqueID: "mod.a", name: "Mod A", version: "1.0.0", nexusModID: nil, nexusFileID: nil, isEnabled: true),
            ModpackEntry(uniqueID: "mod.c", name: "Mod C", version: "1.0.0", nexusModID: nil, nexusFileID: nil, isEnabled: true),
            ModpackEntry(uniqueID: "mod.d", name: "Mod D", version: "1.0.0", nexusModID: nil, nexusFileID: nil, isEnabled: true),
        ])

        let result = try ModpackService.applyModpack(modpack, mods: [modA, modB, modC], settings: settings)

        // A already correct, C enabled, B disabled (not in profile), D missing.
        XCTAssertTrue(modA.isEnabled)
        XCTAssertTrue(modC.isEnabled)
        XCTAssertFalse(modB.isEnabled)

        XCTAssertTrue(exists(modsDir.appending(path: "A")))
        XCTAssertTrue(exists(modsDir.appending(path: "C")))
        XCTAssertTrue(exists(disabledDir.appending(path: "B")))

        XCTAssertEqual(result.enabled, ["Mod C"])
        XCTAssertEqual(result.disabled, ["Mod B"])
        XCTAssertEqual(result.missing.map(\.uniqueID), ["mod.d"])
        XCTAssertEqual(result.alreadyCorrect, 1)
        XCTAssertTrue(result.failures.isEmpty)
    }

    // MARK: - Case-insensitive uniqueID matching (Phase 2f)

    /// An entry whose uniqueID differs only in case from an installed mod still
    /// matches: the mod ends enabled, and is never reported missing or disabled.
    func testCaseInsensitiveUniqueIDMatches() throws {
        let mod = try installMod(
            baseDir: disabledDir,
            folderName: "ContentPatcher",
            uniqueID: "Pathoschild.ContentPatcher",
            name: "Content Patcher",
            isEnabled: false
        )

        let modpack = makeModpack(entries: [
            // Lower-cased id, differs only in case from the installed mod.
            ModpackEntry(uniqueID: "pathoschild.contentpatcher", name: "Content Patcher", version: "1.0.0", nexusModID: nil, nexusFileID: nil, isEnabled: true),
        ])

        let result = try ModpackService.applyModpack(modpack, mods: [mod], settings: settings)

        XCTAssertTrue(mod.isEnabled)
        XCTAssertTrue(exists(modsDir.appending(path: "ContentPatcher")))
        XCTAssertEqual(result.enabled, ["Content Patcher"])
        XCTAssertTrue(result.missing.isEmpty)
        XCTAssertTrue(result.disabled.isEmpty)
        XCTAssertTrue(result.failures.isEmpty)
    }

    // MARK: - Nexus-collection membership by nexusModID (Phase 2g)

    /// Regression guard for the "disable everything" collection bug: a profile of
    /// synthetic `nexus:<id>` entries must resolve installed mods by their real
    /// nexusModID. A matching installed mod stays ENABLED (is in the profile) while
    /// an unrelated installed mod is correctly disabled.
    func testNexusCollectionMembershipKeepsMatchingModEnabled() throws {
        // Installed mod carries a real Nexus update key -> nexusModID 3753.
        let sve = try installMod(
            baseDir: modsDir,
            folderName: "SVE",
            uniqueID: "FlashShifter.StardewValleyExpandedCP",
            name: "Stardew Valley Expanded",
            isEnabled: true,
            updateKeys: ["Nexus:3753"]
        )
        XCTAssertEqual(sve.nexusModID, 3753, "precondition: nexusModID parsed from update key")
        // Unrelated installed mod, not part of the collection.
        let other = try installMod(
            baseDir: modsDir,
            folderName: "Other",
            uniqueID: "some.other.mod",
            name: "Other Mod",
            isEnabled: true
        )

        // Collection entry has a synthetic id but the real nexusModID.
        let modpack = makeModpack(
            entries: [
                ModpackEntry(uniqueID: "nexus:3753", name: "Stardew Valley Expanded", version: nil, nexusModID: 3753, nexusFileID: nil, isEnabled: true),
            ],
            source: .nexusCollection(collectionId: 42)
        )

        let result = try ModpackService.applyModpack(modpack, mods: [sve, other], settings: settings)

        // The installed mod matching by nexusModID must NOT be disabled.
        XCTAssertTrue(sve.isEnabled, "mod matching the collection by nexusModID must stay enabled")
        XCTAssertTrue(exists(modsDir.appending(path: "SVE")))
        XCTAssertFalse(result.disabled.contains("Stardew Valley Expanded"))
        XCTAssertFalse(result.missing.contains(where: { $0.nexusModID == 3753 }))

        // The unrelated mod is correctly disabled (not in the profile).
        XCTAssertFalse(other.isEnabled)
        XCTAssertTrue(exists(disabledDir.appending(path: "Other")))
        XCTAssertEqual(result.disabled, ["Other Mod"])
        XCTAssertTrue(result.failures.isEmpty)
    }

    // MARK: - Duplicate on-disk instances group correctly

    /// Two on-disk copies sharing a uniqueID (one enabled, one disabled) are grouped
    /// as a single mod: applying a profile that enables it keeps the enabled copy
    /// enabled and leaves the disabled copy alone — no crash, sensible result.
    func testDuplicateInstancesGroupWithoutCrashing() throws {
        let enabledCopy = try installMod(baseDir: modsDir, folderName: "Dup", uniqueID: "dup.mod", name: "Dup Mod", isEnabled: true)
        let disabledCopy = try installMod(baseDir: disabledDir, folderName: "Dup", uniqueID: "dup.mod", name: "Dup Mod", isEnabled: false)

        let modpack = makeModpack(entries: [
            ModpackEntry(uniqueID: "dup.mod", name: "Dup Mod", version: "1.0.0", nexusModID: nil, nexusFileID: nil, isEnabled: true),
        ])

        let result = try ModpackService.applyModpack(modpack, mods: [enabledCopy, disabledCopy], settings: settings)

        // The already-enabled instance stays enabled; the disabled copy is untouched.
        XCTAssertTrue(enabledCopy.isEnabled)
        XCTAssertFalse(disabledCopy.isEnabled)
        XCTAssertTrue(exists(modsDir.appending(path: "Dup")))
        XCTAssertTrue(exists(disabledDir.appending(path: "Dup")))
        XCTAssertGreaterThanOrEqual(result.alreadyCorrect, 1)
        XCTAssertTrue(result.missing.isEmpty)
        XCTAssertTrue(result.failures.isEmpty)
    }
    func testCollectionComponentsApplyAndRoundTripAsSeparateMods() throws {
        let core = try installMod(baseDir: modsDir, folderName: "Core", uniqueID: "example.Core",
                                  isEnabled: true, updateKeys: ["Nexus:42"])
        let pack = try installMod(baseDir: disabledDir, folderName: "Pack", uniqueID: "example.Pack",
                                  isEnabled: false, updateKeys: ["Nexus:42"])
        let listing = ModpackEntry(uniqueID: "nexus:42", name: "Example", version: nil,
                                   nexusModID: 42, nexusFileID: 100, isEnabled: true)
        let profile = makeModpack(entries: [listing])
        let result = try ModpackService.applyModpack(profile, mods: [core, pack], settings: settings)
        XCTAssertTrue(core.isEnabled && pack.isEnabled)
        XCTAssertTrue(result.missing.isEmpty && result.failures.isEmpty)

        let archive = tempDir.appending(path: "export.zip")
        try ModpackService.exportAsZIP(profile, mods: [core, pack], settings: settings, to: archive)
        let receiver = tempDir.appending(path: "Receiver")
        try createGameDirectory(at: receiver)
        try settings.selectGameFolder(receiver)
        let (received, installed) = try ModpackService.importFromZIP(at: archive, settings: settings)
        XCTAssertEqual(Set(installed.map(\.id)), Set([core.id, pack.id]))
        XCTAssertEqual(Set(received.entries.filter(\.isEnabled).map(\.uniqueID)), Set([core.id, pack.id]))
        let applied = try ModpackService.applyModpack(received, mods: installed, settings: settings)
        XCTAssertTrue(applied.missing.isEmpty && applied.failures.isEmpty)
        XCTAssertTrue(installed.allSatisfy(\.isEnabled))
    }

    func testLegacyCollectionRespectsExplicitComponentOverride() throws {
        let core = try installMod(baseDir: modsDir, folderName: "Core", uniqueID: "a.Core",
                                  isEnabled: true, updateKeys: ["Nexus:42"])
        let optional = try installMod(baseDir: modsDir, folderName: "Optional", uniqueID: "a.Optional",
                                      isEnabled: true, updateKeys: ["Nexus:42"])
        let legacy = ModpackEntry(uniqueID: "", name: "Example", version: nil,
                                  nexusModID: 42, nexusFileID: 100, isEnabled: true)
        let override = ModpackEntry(uniqueID: "A.OPTIONAL", name: "Optional", version: nil,
                                    nexusModID: 42, nexusFileID: nil, isEnabled: false)
        let result = try ModpackService.applyModpack(makeModpack(entries: [legacy, override]),
                                                     mods: [core, optional], settings: settings)
        XCTAssertTrue(result.failures.isEmpty && result.missing.isEmpty)
        XCTAssertTrue(core.isEnabled)
        XCTAssertFalse(optional.isEnabled)
    }

    func testMissingConcreteComponentDoesNotSelectAnotherFromSameListing() throws {
        let installed = try installMod(baseDir: modsDir, folderName: "Sibling", uniqueID: "a.Sibling",
                                       isEnabled: true, updateKeys: ["Nexus:42"])
        let missing = ModpackEntry(uniqueID: "a.Missing", name: "Missing", version: nil,
                                   nexusModID: 42, nexusFileID: nil, isEnabled: true)
        let profile = makeModpack(entries: [missing])
        let result = try ModpackService.applyModpack(profile, mods: [installed], settings: settings)
        XCTAssertEqual(result.missing.map(\.uniqueID), [missing.uniqueID])
        XCTAssertFalse(installed.isEnabled)
        let archive = tempDir.appending(path: "backup.zip")
        try Data("previous backup".utf8).write(to: archive)
        XCTAssertThrowsError(try ModpackService.exportAsZIP(profile, mods: [installed], settings: settings, to: archive))
        XCTAssertEqual(read(archive), "previous backup")
    }

    func testCollectionMetadataUsesTheCopySelectedForExport() throws {
        let old = try installMod(baseDir: disabledDir, folderName: "Old", uniqueID: "Example.Mod", version: "1.0.0", isEnabled: false, updateKeys: ["Nexus:42"])
        let current = try installMod(baseDir: modsDir, folderName: "Current", uniqueID: "example.mod", version: "2.0.0", isEnabled: true, updateKeys: ["Nexus:42"])
        let listing = ModpackEntry(uniqueID: "nexus:42", name: "Listing", version: nil, nexusModID: 42, nexusFileID: 100, isEnabled: true)
        let resolved = ModpackService.resolvedEntries([listing], mods: [old, current])
        XCTAssertEqual(resolved.count, 1)
        XCTAssertEqual(resolved.first?.name, "Current")
        XCTAssertEqual(resolved.first?.version, "2.0.0")

        try ModManagementService.disableMod(current, settings: settings)
        let archive = tempDir.appending(path: "versions.zip")
        try ModpackService.exportAsZIP(makeModpack(entries: [listing]), mods: [old, current], settings: settings, to: archive)
        let receiver = tempDir.appending(path: "Receiver")
        try createGameDirectory(at: receiver)
        try settings.selectGameFolder(receiver)
        let (received, installed) = try ModpackService.importFromZIP(at: archive, settings: settings)
        XCTAssertEqual(received.entries.first?.version, "2.0.0")
        XCTAssertEqual(installed.first?.manifest.version, received.entries.first?.version)
    }

    @MainActor
    func testSharingACollectionPreservesAnExplicitlyDisabledComponent() throws {
        let core = try installMod(baseDir: modsDir, folderName: "Core", uniqueID: "Example.Core", isEnabled: true, updateKeys: ["Nexus:42"])
        let pack = try installMod(baseDir: modsDir, folderName: "Pack", uniqueID: "Example.Pack", isEnabled: true, updateKeys: ["Nexus:42"])
        let listing = ModpackEntry(uniqueID: "nexus:42", name: "Listing", version: nil, nexusModID: 42, nexusFileID: nil, isEnabled: true)
        let profile = makeModpack(entries: [listing, ModpackEntry(mod: pack, isEnabled: false)])
        let state = AppState(settings: settings)
        state.mods = [core, pack]

        let smm = tempDir.appending(path: "shared.smm")
        state.shareModpackAsSMM(profile, to: smm)
        let received = try ShareableModpack.fromJSON(Data(contentsOf: smm)).toModpack()
        XCTAssertEqual(received.entries.map(\.uniqueID), [core.id])
        let applied = try ModpackService.applyModpack(received, mods: state.mods, settings: settings)
        XCTAssertTrue(applied.failures.isEmpty && applied.missing.isEmpty)
        XCTAssertTrue(core.isEnabled)
        XCTAssertFalse(pack.isEnabled)

        let json = tempDir.appending(path: "shared.json")
        state.exportModpack(profile, asZIP: false, to: json)
        let allEntries = try ModpackService.importFromJSON(at: json).entries
        XCTAssertEqual(allEntries.filter(\.isEnabled).map(\.uniqueID), [core.id])
        XCTAssertEqual(allEntries.filter { !$0.isEnabled }.map(\.uniqueID), [pack.id])
    }
}
