import Foundation

enum AppTheme: String, CaseIterable, Identifiable {
    case stardew = "Stardew"
    case pink = "Pink"
    case night = "Night"
    case rainyValley = "Rainy Valley"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .stardew: L.s("theme_stardew")
        case .pink: L.s("theme_pink")
        case .night: L.s("theme_night")
        case .rainyValley: L.s("theme_rainy_valley")
        }
    }

    static var current: AppTheme {
        AppTheme(rawValue: UserDefaults.standard.string(forKey: DefaultsKey.appTheme) ?? "Stardew") ?? .stardew
    }
}

@Observable
final class AppSettings {
    /// Called whenever the Nexus API key changes so a single dependent (the Nexus API actor,
    /// wired by AppState) is updated in one place instead of every request site re-pushing the
    /// key. Not part of observation.
    @ObservationIgnored
    var onNexusAPIKeyChange: ((String?) -> Void)?

    private let defaults: UserDefaults
    private let useKeychain: Bool

    private var libraryKey: String {
        URL(filePath: gamePath).standardizedFileURL.resolvingSymlinksInPath().path
    }

    var savedActiveModpackID: UUID? {
        get {
            guard !gamePath.isEmpty,
                  let value = defaults.dictionary(forKey: DefaultsKey.activeModpacks)?[libraryKey] as? String
            else { return nil }
            return UUID(uuidString: value)
        }
        set {
            guard isGamePathValid else { return }
            var selections = defaults.dictionary(forKey: DefaultsKey.activeModpacks) as? [String: String] ?? [:]
            selections[libraryKey] = newValue?.uuidString
            defaults.set(selections, forKey: DefaultsKey.activeModpacks)
        }
    }

    var gamePath: String {
        didSet { defaults.set(gamePath, forKey: DefaultsKey.gamePath) }
    }
    var theme: AppTheme {
        didSet { defaults.set(theme.rawValue, forKey: DefaultsKey.appTheme) }
    }
    var nexusAPIKey: String? {
        didSet {
            if useKeychain, let nexusAPIKey {
                try? KeychainService.save(apiKey: nexusAPIKey)
            } else if useKeychain {
                KeychainService.delete()
            }
            onNexusAPIKeyChange?(nexusAPIKey)
        }
    }
    var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: DefaultsKey.hasCompletedOnboarding) }
    }
    var enableSounds: Bool {
        didSet { defaults.set(enableSounds, forKey: DefaultsKey.enableSounds) }
    }
    var showSMAPIConsole: Bool {
        didSet { defaults.set(showSMAPIConsole, forKey: DefaultsKey.showSMAPIConsole) }
    }
    var language: String {
        didSet { defaults.set(language, forKey: DefaultsKey.appLanguage) }
    }
    var isAPIKeyValidated: Bool = false
    var nexusUserName: String?
    var isNexusPremium: Bool = false

    var modsDirectoryURL: URL {
        URL(filePath: gamePath).appending(path: "Mods")
    }

    var disabledModsDirectoryURL: URL {
        URL(filePath: gamePath).appending(path: "Mods_Disabled")
    }

    var modpacksDirectoryURL: URL {
        URL(filePath: gamePath).appending(path: "Modpacks")
    }

    var smapiURL: URL {
        URL(filePath: gamePath).appending(path: "StardewModdingAPI")
    }

    var isSMAPIInstalled: Bool {
        isGamePathValid && FileManager.default.isExecutableFile(atPath: smapiURL.path(percentEncoded: false))
    }

    var isGamePathValid: Bool {
        gamePath.hasPrefix("/") && GamePathDetector.containsGameFiles(URL(filePath: gamePath))
    }

    func selectGameFolder(_ url: URL) throws {
        guard let directory = GamePathDetector.gameDirectory(at: url.path(percentEncoded: false)) else {
            throw InvalidGameFolder()
        }
        gamePath = directory.path(percentEncoded: false)
    }

    func requireGameFolder() throws {
        guard isGamePathValid else { throw InvalidGameFolder() }
    }

    /// File operations only read library paths. Pin the path before leaving the main actor.
    func forFileOperations() -> AppSettings {
        AppSettings(library: self)
    }

    private init(library: AppSettings) {
        defaults = library.defaults
        useKeychain = false
        gamePath = library.gamePath
        theme = library.theme
        hasCompletedOnboarding = library.hasCompletedOnboarding
        enableSounds = library.enableSounds
        showSMAPIConsole = library.showSMAPIConsole
        language = library.language
    }

    init(defaults: UserDefaults = .standard, useKeychain: Bool = true) {
        self.defaults = defaults
        self.useKeychain = useKeychain
        theme = AppTheme(rawValue: defaults.string(forKey: DefaultsKey.appTheme) ?? "Stardew") ?? .stardew
        hasCompletedOnboarding = defaults.bool(forKey: DefaultsKey.hasCompletedOnboarding)
        enableSounds = defaults.object(forKey: DefaultsKey.enableSounds) == nil ? true : defaults.bool(forKey: DefaultsKey.enableSounds)
        showSMAPIConsole = defaults.object(forKey: DefaultsKey.showSMAPIConsole) == nil ? true : defaults.bool(forKey: DefaultsKey.showSMAPIConsole)
        language = defaults.string(forKey: DefaultsKey.appLanguage) ?? "system"
        if let saved = defaults.string(forKey: DefaultsKey.gamePath), !saved.isEmpty {
            gamePath = GamePathDetector.gameDirectory(at: saved)?.path(percentEncoded: false) ?? saved
            // Existing users already have a game path — skip onboarding
            if !hasCompletedOnboarding {
                hasCompletedOnboarding = true
                defaults.set(true, forKey: DefaultsKey.hasCompletedOnboarding)
            }
        } else {
            gamePath = GamePathDetector.detect() ?? ""
        }
        // Migrate API key from UserDefaults to Keychain
        if useKeychain, let legacyKey = defaults.string(forKey: DefaultsKey.legacyNexusAPIKey), !legacyKey.isEmpty {
            try? KeychainService.save(apiKey: legacyKey)
            defaults.removeObject(forKey: DefaultsKey.legacyNexusAPIKey)
            nexusAPIKey = legacyKey
        } else {
            nexusAPIKey = useKeychain ? KeychainService.load() : nil
        }
    }
}
