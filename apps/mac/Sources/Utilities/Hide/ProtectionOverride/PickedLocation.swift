import AppKit

/// A protected file or folder in the user's Library that Console may use once they pick it in an Open dialog.
@MainActor
struct PickedLocation {
    let id: String
    /// From the home folder. A path without an extension is a folder.
    let path: String
    let title: String
    let message: String

    private var url: URL { FileManager.default.homeDirectoryForCurrentUser.appending(path: path).standardizedFileURL }
    private var savedKey: String { "hide.access.\(id)" }

    /// Asks for it, already selected so Allow is the only click. Returns whether the user allowed it.
    func pick() -> Bool {
        let isFolder = url.pathExtension.isEmpty
        let guardrail = PickOnly(url)
        let dialog = NSOpenPanel()
        dialog.title = title
        dialog.message = message
        dialog.prompt = "Allow"
        dialog.directoryURL = url
        dialog.canChooseDirectories = isFolder
        dialog.canChooseFiles = !isFolder
        dialog.showsHiddenFiles = true
        dialog.delegate = guardrail
        NSApp.activate()
        guard dialog.runModal() == .OK, let choice = dialog.url, guardrail.allows(choice) else { return false }
        use(choice)
        save(choice)
        return true
    }

    /// Uses an earlier choice again. macOS remembers it too; this covers the times it doesn't.
    func reopen() {
        var needsSaving = false
        guard let saved = UserDefaults.standard.data(forKey: savedKey),
            let choice = try? URL(
                resolvingBookmarkData: saved, options: .withSecurityScope, bookmarkDataIsStale: &needsSaving)
        else { return }
        use(choice)
        if needsSaving { save(choice) }
    }

    /// Never given back: Console needs it for as long as it runs.
    private func use(_ choice: URL) { _ = choice.startAccessingSecurityScopedResource() }

    private func save(_ choice: URL) {
        guard let bookmark = try? choice.bookmarkData(options: .withSecurityScope) else { return }
        UserDefaults.standard.set(bookmark, forKey: savedKey)
    }
}

/// Greys out everything in an Open dialog but one location.
private final class PickOnly: NSObject, NSOpenSavePanelDelegate {
    private let wanted: URL
    init(_ wanted: URL) { self.wanted = wanted }

    func allows(_ url: URL) -> Bool { url.standardizedFileURL.path == wanted.path }
    func panel(_ sender: Any, shouldEnable url: URL) -> Bool { allows(url) }
}
