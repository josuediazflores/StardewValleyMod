import Foundation

enum SMAPIInstallService {
    private static let releasesURL = "https://api.github.com/repos/Pathoschild/SMAPI/releases/latest"

    struct Release {
        let version: String
        let downloadURL: URL
    }

    static func fetchLatestRelease() async throws -> Release {
        guard let url = URL(string: releasesURL) else { throw SMAPIInstallError.fetchFailed }

        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("StardewModManager", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw SMAPIInstallError.fetchFailed
        }
        return try parseRelease(data)
    }

    static func parseRelease(_ data: Data) throws -> Release {
        struct GitHubRelease: Decodable {
            let tagName: String
            let assets: [Asset]?

            struct Asset: Decodable {
                let name: String
                let browserDownloadUrl: String

                enum CodingKeys: String, CodingKey {
                    case name
                    case browserDownloadUrl = "browser_download_url"
                }
            }

            enum CodingKeys: String, CodingKey {
                case tagName = "tag_name"
                case assets
            }
        }

        let release = try JSONDecoder().decode(GitHubRelease.self, from: data)
        let version = release.tagName.hasPrefix("v") ? String(release.tagName.dropFirst()) : release.tagName

        // GitHub also lists a double-zipped variant of the same release.
        let installerName = "SMAPI-\(version)-installer.zip"
        guard let asset = release.assets?.first(where: { $0.name == installerName }),
              let downloadURL = URL(string: asset.browserDownloadUrl),
              downloadURL.scheme == "https", downloadURL.host == "github.com",
              downloadURL.pathComponents == ["/", "Pathoschild", "SMAPI", "releases", "download", release.tagName, installerName] else {
            throw SMAPIInstallError.noDownloadURL
        }

        return Release(version: version, downloadURL: downloadURL)
    }

    static func downloadAndInstall(to gamePath: String) async throws {
        guard let gameDir = GamePathDetector.gameDirectory(at: gamePath) else {
            throw SMAPIInstallError.invalidGameDirectory
        }
        let release = try await fetchLatestRelease()
        let (tempZipURL, response) = try await URLSession.shared.download(from: release.downloadURL)
        defer { try? FileManager.default.removeItem(at: tempZipURL) }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw SMAPIInstallError.downloadFailed
        }
        try install(archive: tempZipURL, releaseVersion: release.version, gameDirectory: gameDir)
    }

    static func install(archive: URL, releaseVersion: String, gameDirectory: URL) throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appending(path: "SMAPIInstall-\(UUID().uuidString)")
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        try ArchiveService.extract(archive, to: tempDir)
        let macOSDir = tempDir.appending(path: "SMAPI \(releaseVersion) installer/internal/macOS")
        let installer = macOSDir.appending(path: "SMAPI.Installer")
        guard fm.isExecutableFile(atPath: installer.path),
              fm.fileExists(atPath: macOSDir.appending(path: "install.dat").path) else {
            throw SMAPIInstallError.installFilesNotFound
        }

        // The macOS .command wrapper ignores arguments. The installer itself accepts
        // an explicit game path and performs the launcher backup and dependency setup.
        let process = Process()
        process.executableURL = installer
        process.currentDirectoryURL = macOSDir
        process.arguments = ["--install", "--no-prompt", "--game-path", gameDirectory.path]
        var environment = ProcessInfo.processInfo.environment
        environment["TMPDIR"] = tempDir.path
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        let log = Pipe()
        process.standardOutput = log
        process.standardError = log
        try process.run()
        let output = log.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        // Some installer errors return exit code zero. Check for the installed runtime too.
        guard process.terminationStatus == 0,
              fm.isExecutableFile(atPath: gameDirectory.appending(path: "StardewModdingAPI").path),
              fm.fileExists(atPath: gameDirectory.appending(path: "StardewModdingAPI.deps.json").path) else {
            let details = String(decoding: output.suffix(1500), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            throw SMAPIInstallError.installFailed(details)
        }
    }

    enum SMAPIInstallError: LocalizedError {
        case fetchFailed
        case noDownloadURL
        case downloadFailed
        case invalidGameDirectory
        case installFilesNotFound
        case installFailed(String)

        var errorDescription: String? {
            switch self {
            case .fetchFailed: return "Could not fetch SMAPI release info from GitHub."
            case .noDownloadURL: return "The latest SMAPI release has no matching installer archive."
            case .downloadFailed: return "Failed to download the SMAPI installer."
            case .invalidGameDirectory: return "Choose the Stardew Valley game folder containing Stardew Valley.dll."
            case .installFilesNotFound: return "Could not find SMAPI install files in the downloaded archive."
            case .installFailed(let details):
                return details.isEmpty ? "The SMAPI installer did not finish successfully." : "SMAPI installation failed.\n\(details)"
            }
        }
    }
}
