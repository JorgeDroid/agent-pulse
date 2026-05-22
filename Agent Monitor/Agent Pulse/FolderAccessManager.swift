import AppKit
import Combine

class FolderAccessManager: ObservableObject {
    @Published var hasAccess: Bool = false
    @Published var monitoredFolderURL: URL? = nil
    @Published var claudeFolderMissing: Bool = false

    private let hasGrantedKey = "hasGrantedClaudeAccess"
    private let savedPathKey = "savedClaudeFolderPath"

    init() {
        // Only restore access if the user previously granted it
        if UserDefaults.standard.bool(forKey: hasGrantedKey) {
            restoreAccess()
        }
    }

    // MARK: - Restore

    private func restoreAccess() {
        // Try saved custom path first, then fall back to ~/.claude
        let savedPath = UserDefaults.standard.string(forKey: savedPathKey)
        let targetURL: URL

        if let path = savedPath {
            targetURL = URL(fileURLWithPath: path)
        } else {
            targetURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")
        }

        if FileManager.default.fileExists(atPath: targetURL.path) {
            monitoredFolderURL = targetURL
            hasAccess = true
        } else {
            // Previously granted but folder is now missing
            claudeFolderMissing = true
            revokeAccess()
        }
    }

    // MARK: - One-tap grant (uses ~/.claude directly)

    func grantAccess() {
        let claudeURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")
        if FileManager.default.fileExists(atPath: claudeURL.path) {
            monitoredFolderURL = claudeURL
            hasAccess = true
            claudeFolderMissing = false
            UserDefaults.standard.set(true, forKey: hasGrantedKey)
            UserDefaults.standard.removeObject(forKey: savedPathKey) // default path, no need to save
        } else {
            claudeFolderMissing = true
        }
    }

    // MARK: - NSOpenPanel (custom folder)

    func promptForAccess() {
        let panel = NSOpenPanel()
        panel.message = "Select your Claude Code folder to monitor agent activity."
        panel.prompt = "Grant Access"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.showsHiddenFiles = true
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser

        panel.begin { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            DispatchQueue.main.async {
                self.monitoredFolderURL = url
                self.hasAccess = true
                self.claudeFolderMissing = false
                UserDefaults.standard.set(true, forKey: self.hasGrantedKey)
                UserDefaults.standard.set(url.path, forKey: self.savedPathKey)
            }
        }
    }

    // MARK: - Revoke

    func clearAccess() {
        revokeAccess()
    }

    private func revokeAccess() {
        monitoredFolderURL = nil
        hasAccess = false
        UserDefaults.standard.removeObject(forKey: hasGrantedKey)
        UserDefaults.standard.removeObject(forKey: savedPathKey)
    }
}
