import Foundation

/// Recursively finds mod folders (directories containing a `manifest.json`) under
/// `dir`, skipping any folder nested inside an already-found mod so a mod's own
/// bundled sub-mods aren't imported twice. Consolidates the identical walk that
/// ModManagementService, ModpackService, and ModDiscoveryService each carried.
enum ModFolderScanner {
    /// - Parameters:
    ///   - dir: Directory to scan.
    ///   - excluding: Path substrings to skip (e.g. `["Mods_backup"]`); any manifest
    ///     whose parent path contains one of these is ignored entirely.
    ///   - fm: FileManager to use.
    /// - Returns: The parent directory of each qualifying `manifest.json`, in
    ///   enumeration order.
    static func findModFolders(in dir: URL, includeRoot: Bool = true, excluding: [String] = [], fm: FileManager = .default) -> [URL] {
        func containsManifest(_ folder: URL) -> Bool {
            fm.fileExists(atPath: folder.appending(path: "manifest.json").path(percentEncoded: false))
        }

        if includeRoot, containsManifest(dir) { return [dir] }
        guard let enumerator = fm.enumerator(
            at: dir,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        var result: [URL] = []
        for case let folder as URL in enumerator {
            guard let values = try? folder.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                  values.isDirectory == true, values.isSymbolicLink != true else { continue }
            if excluding.contains(where: { folder.path(percentEncoded: false).contains($0) }) {
                enumerator.skipDescendants()
            } else if containsManifest(folder) {
                result.append(folder)
                enumerator.skipDescendants()
            }
        }
        return result
    }
}
