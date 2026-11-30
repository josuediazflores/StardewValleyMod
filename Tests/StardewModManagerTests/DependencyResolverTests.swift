import XCTest
@testable import StardewModManager

final class DependencyResolverTests: XCTestCase {
    private func mod(_ id: String, version: String = "1.0", enabled: Bool = true,
                     fields: [String: Any] = [:]) throws -> Mod {
        var json: [String: Any] = ["Name": id, "UniqueID": id, "Author": "Test", "Version": version]
        json.merge(fields) { _, new in new }
        let data = try JSONSerialization.data(withJSONObject: json)
        let manifest = try JSONDecoder().decode(ModManifest.self, from: data)
        return Mod(manifest: manifest, folderName: id, folderURL: URL(filePath: "/\(id)"), isEnabled: enabled)
    }

    func testBothKindsOfDependencyReportRequiredAndActiveVersions() throws {
        let dep = ["UniqueID": "example.lib", "MinimumVersion": "2.0"]
        let dependent = try mod("Example.Mod", fields: ["Dependencies": [dep]])
        let pack = try mod("Example.Pack", fields: ["ContentPackFor": dep])
        let active = try mod("Example.Lib", version: "1.9.8")
        let inactive = try mod("Example.Lib", version: "2.1", enabled: false)
        let mods = [inactive, dependent, active, pack]
        DependencyResolver.resolveAll(mods: mods)
        for item in [dependent, pack] {
            let result = try XCTUnwrap(item.resolvedDependencies.first)
            XCTAssertEqual(result.entry.minimumVersion, "2.0")
            XCTAssertEqual(result.status, .versionMismatch(required: "2.0", installed: "1.9.8"))
            let warning = try XCTUnwrap(DependencyResolver.checkEnableRequirements(mod: item, allMods: mods))
            XCTAssertEqual(warning.dependentMods.count, 1)
            XCTAssertTrue(warning.message.contains(active.manifest.name))
        }

        active.isEnabled = false
        inactive.isEnabled = true
        DependencyResolver.resolveAll(mods: mods)
        for item in [dependent, pack] {
            XCTAssertEqual(item.resolvedDependencies.first?.status, .satisfied)
            XCTAssertNil(DependencyResolver.warning(for: item))
        }
    }

    func testOptionalDependencyChecksMinimumOnlyWhenEnabled() throws {
        let requirement: [String: Any] = ["UniqueID": "Lib", "MinimumVersion": "3.0", "IsRequired": false]
        let dependent = try mod("Mod", fields: ["Dependencies": [requirement]])
        let lib = try mod("Lib", enabled: false)
        XCTAssertNil(DependencyResolver.checkEnableRequirements(mod: dependent, allMods: [dependent]))
        XCTAssertNil(DependencyResolver.checkEnableRequirements(mod: dependent, allMods: [dependent, lib]))
        lib.isEnabled = true
        XCTAssertNotNil(DependencyResolver.checkEnableRequirements(mod: dependent, allMods: [dependent, lib]))
    }

    func testMultipleEnabledCopiesAreAmbiguousRegardlessOfOrder() throws {
        let dependent = try mod("Mod", fields: ["Dependencies": [["UniqueID": "LIB", "MinimumVersion": "2.0"]]])
        let older = try mod("Lib", version: "1.0")
        let newer = try mod("Lib", version: "2.0")
        for copies in [[newer, older], [older, newer]] {
            DependencyResolver.resolveAll(mods: copies + [dependent])
            XCTAssertEqual(dependent.resolvedDependencies.first?.status, .duplicate)
            XCTAssertNotNil(DependencyResolver.warning(for: dependent))
        }
    }

    func testLegacyVersionObjectsAndBlankOptionalMinimum() throws {
        let version: [String: Any] = ["majorVersion": 2, "MinorVersion": 1, "PrereleaseTag": "beta"]
        let installed = try mod("Lib", fields: ["Version": version, "MinimumApiVersion": ["MajorVersion": 3]])
        XCTAssertEqual(installed.manifest.version, "2.1.0-beta")
        XCTAssertEqual(installed.manifest.minimumApiVersion, "3.0.0")
        let parent: [String: Any] = ["UniqueID": "Lib", "MinimumVersion": ["MajorVersion": 2, "MinorVersion": 1]]
        let dependent = try mod("Pack", fields: ["ContentPackFor": parent])
        let blank = try mod("Mod", fields: ["Dependencies": [["UniqueID": "Lib", "MinimumVersion": "  "]]])
        DependencyResolver.resolveAll(mods: [installed, dependent, blank])
        XCTAssertEqual(dependent.resolvedDependencies.first?.status, .versionMismatch(required: "2.1.0", installed: "2.1.0-beta"))
        XCTAssertEqual(blank.resolvedDependencies.first?.status, .satisfied)
    }

    func testManifestVersionOrdering() {
        for (installed, minimum, meetsMinimum) in [
            ("2.0", "2.0.0", true),
            ("1.10.0", "1.9.3", true),
            ("1.2.0", "1.10", false),
            ("2.0-beta.10", "2.0-beta.2", true),
            ("2.0-beta.2", "2.0-beta.10", false),
            ("2.0-rc.1", "2.0", false),
            ("2.0", "2.0-rc", true),
            ("2.0-unofficial.3", "2.0-beta", false),
            ("2.0-Beta-1+local", "2.0-beta.1+release", true),
            ("1.0+dev", "1.0+release", true),
            ("1.0-beta.", "1.0-beta", true),
            ("1.0-beta", "1.0-beta.", false),
            ("1.0-beta..1", "1.0-alpha", false),
            ("0.0", "0.0", false),
            ("0.0.0+build", "0.0", false),
            ("2.0", "0.0.0", false),
            ("0.0.1", "0.0.1", true),
            ("2.0.0.1", "2.0", false),
            ("2.01", "1.0", false),
            ("2147483648.0", "1.0", false),
            ("invalid", "1.0", false),
            ("2.0", "invalid", false)
        ] {
            XCTAssertEqual(SMAPIModVersion.satisfies(installed: installed, minimum: minimum),
                           meetsMinimum, "\(installed) >= \(minimum)")
        }
    }
}
