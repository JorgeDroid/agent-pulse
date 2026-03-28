import AppKit
import Combine

class FolderAccessManager: ObservableObject {
    @Published var hasAccess: Bool = false
    @Published var monitoredFolderURL: URL? = nil
    
    private let bookmarkKey = "ClaudeFolderBookmark"
    
    init() {
        restoreAccess()
    }
    
    func restoreAccess() {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return }
        
        var isStale = false
        do {
            let url = try URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &isStale)
            
            if isStale {
                // Should regenerate bookmark
            }
            
            if url.startAccessingSecurityScopedResource() {
                self.monitoredFolderURL = url
                self.hasAccess = true
            }
        } catch {
            print("Failed to restore folder access: \(error)")
        }
    }
    
    func promptForAccess() {
        let openPanel = NSOpenPanel()
        openPanel.message = "Please select the '.claude' folder inside your Home directory so the App can monitor Agent logs."
        openPanel.prompt = "Allow Access"
        openPanel.canChooseFiles = false
        openPanel.canChooseDirectories = true
        openPanel.canCreateDirectories = false
        openPanel.showsHiddenFiles = true
        
        // Target the .claude directory directly so you aren't granting access to your entire Home folder
        let claudeURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")
        openPanel.directoryURL = claudeURL
        
        // Ensure the app comes to the foreground to show the panel
        NSApp.activate(ignoringOtherApps: true)
        
        let response = openPanel.runModal()
        if response == .OK, let url = openPanel.url {
            self.saveBookmark(for: url)
        }
    }
    
    private func saveBookmark(for url: URL) {
        do {
            let bookmarkData = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
            UserDefaults.standard.set(bookmarkData, forKey: bookmarkKey)
            
            if url.startAccessingSecurityScopedResource() {
                DispatchQueue.main.async {
                    self.monitoredFolderURL = url
                    self.hasAccess = true
                }
            }
        } catch {
            print("Failed to save bookmark: \(error)")
        }
    }
    
    func clearAccess() {
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
        self.monitoredFolderURL = nil
        self.hasAccess = false
    }
}
