import AppKit

@MainActor
private final class GameFolderValidator: NSObject, NSOpenSavePanelDelegate {
    func panel(_ sender: Any, validate url: URL) throws {
        guard GamePathDetector.gameDirectory(at: url.path(percentEncoded: false)) != nil else {
            throw InvalidGameFolder()
        }
    }
}

extension AppState {
    func chooseGameFolder() {
        let panel = NSOpenPanel()
        let validator = GameFolderValidator()
        panel.delegate = validator
        panel.treatsFilePackagesAsDirectories = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.title = L.s("library_choose_game_folder")
        panel.message = L.s("onboarding_game_dir_hint")
        guard withExtendedLifetime(validator, { panel.runModal() }) == .OK, let url = panel.url else { return }
        do {
            try settings.selectGameFolder(url)
            loadMods()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
