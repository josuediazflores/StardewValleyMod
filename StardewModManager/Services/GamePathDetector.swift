import Foundation

struct InvalidGameFolder: LocalizedError {
    var errorDescription: String? { L.s("library_requires_game_folder") }
}

enum GamePathDetector {
    private static let standardPaths = [
        // Steam
        "~/Library/Application Support/Steam/steamapps/common/Stardew Valley/Contents/MacOS",
        "~/Library/Application Support/Steam/steamapps/common/Stardew Valley (game preview)/Contents/MacOS",
        // Mac App Store
        "/Applications/Stardew Valley.app/Contents/MacOS",
        "~/Applications/Stardew Valley.app/Contents/MacOS",
        // GOG
        "/Applications/Stardew Valley - GOG.com.app/Contents/MacOS",
    ]

    static func detect() -> String? {
        var paths = standardPaths.map { NSString(string: $0).expandingTildeInPath }
        let vdfPath = NSString(string: "~/Library/Application Support/Steam/steamapps/libraryfolders.vdf").expandingTildeInPath
        if let vdfContents = try? String(contentsOfFile: vdfPath, encoding: .utf8) {
            paths += parseLibraryFolders(vdf: vdfContents).map {
                ($0 as NSString).appendingPathComponent("steamapps/common/Stardew Valley/Contents/MacOS")
            }
        }
        let games = paths.compactMap { gameDirectory(at: $0) }
        let modded = games.first { FileManager.default.isExecutableFile(atPath: $0.appending(path: "StardewModdingAPI").path) }
        return (modded ?? games.first)?.path
    }

    /// Both Steam's game folder and a standalone .app can wrap the actual game in Contents/MacOS.
    static func gameDirectory(at path: String) -> URL? {
        guard path.hasPrefix("/") else { return nil }
        let selected = URL(filePath: path, directoryHint: .isDirectory)
        return [selected, selected.appending(path: "Contents/MacOS")].first(where: containsGameFiles)
    }

    static func containsGameFiles(_ directory: URL) -> Bool {
        ["Stardew Valley.dll", "Stardew Valley.deps.json"].allSatisfy { name in
            (try? directory.appending(path: name).resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }
    }

    private static func parseLibraryFolders(vdf: String) -> [String] {
        var paths: [String] = []
        // Simple VDF parser: look for "path" keys
        let pattern = #""path"\s+"([^"]+)""#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return paths }
        let matches = regex.matches(in: vdf, range: NSRange(vdf.startIndex..., in: vdf))
        for match in matches {
            if let range = Range(match.range(at: 1), in: vdf) {
                paths.append(String(vdf[range]))
            }
        }
        return paths
    }
}
