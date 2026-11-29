import Foundation
import XCTest
@testable import StardewModManager

final class SMAPIInstallTests: XCTestCase {
    func testSelectsOfficialSingleZipRegardlessOfAssetOrder() throws {
        let base = "https://github.com/Pathoschild/SMAPI/releases/download/4.5.2/"
        let names = ["SMAPI-4.5.2-installer-double-zipped.zip", "SMAPI-4.5.2-installer.zip"]
        let assets = names.map { ["name": $0, "browser_download_url": base + $0] }
        let data = try JSONSerialization.data(withJSONObject: ["tag_name": "4.5.2", "assets": assets])
        XCTAssertEqual(try SMAPIInstallService.parseRelease(data).downloadURL.absoluteString, base + names[1])

        let wrapperOnly = try JSONSerialization.data(withJSONObject: ["tag_name": "4.5.2", "assets": [assets[0]]])
        XCTAssertThrowsError(try SMAPIInstallService.parseRelease(wrapperOnly))
    }

    func testFreshInstallUsesSelectedGameAndNonInteractiveInstaller() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appending(path: UUID().uuidString)
        let bundle = temp.appending(path: "Stardew Valley.app")
        let game = bundle.appending(path: "Contents/MacOS", directoryHint: .isDirectory)
        try fm.createDirectory(at: game, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }
        XCTAssertNil(GamePathDetector.gameDirectory(at: bundle.path))
        try Data().write(to: game.appending(path: "Stardew Valley.dll"))
        try Data("fixture".utf8).write(to: game.appending(path: "Stardew Valley.deps.json"))
        let selected = try XCTUnwrap(GamePathDetector.gameDirectory(at: bundle.path))
        XCTAssertEqual(selected.path, game.path)

        let package = temp.appending(path: "SMAPI 4.5.2 installer")
        let mac = package.appending(path: "internal/macOS")
        try fm.createDirectory(at: mac, withIntermediateDirectories: true)
        try Data().write(to: mac.appending(path: "install.dat"))
        let installer = mac.appending(path: "SMAPI.Installer")
        let script = """
        #!/bin/sh
        set -eu
        test "$#" = 4 && test "$1" = --install && test "$2" = --no-prompt && test "$3" = --game-path || exit 1
        cp "$4/Stardew Valley.deps.json" "$4/StardewModdingAPI.deps.json"
        touch "$4/StardewModdingAPI"
        chmod +x "$4/StardewModdingAPI"
        """
        try script.write(to: installer, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: installer.path)
        let zip = temp.appending(path: "installer.zip")
        let compress = Process()
        compress.executableURL = URL(filePath: "/usr/bin/ditto")
        compress.arguments = ["-ck", "--keepParent", package.path, zip.path]
        try compress.run()
        compress.waitUntilExit()
        XCTAssertEqual(compress.terminationStatus, 0)

        try SMAPIInstallService.install(archive: zip, releaseVersion: "4.5.2", gameDirectory: selected)
        XCTAssertTrue(fm.isExecutableFile(atPath: game.appending(path: "StardewModdingAPI").path))
        XCTAssertEqual(try Data(contentsOf: game.appending(path: "StardewModdingAPI.deps.json")), Data("fixture".utf8))
        XCTAssertFalse(fm.fileExists(atPath: game.appending(path: "install.dat").path))
    }
}
