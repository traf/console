import AppKit

/// How an app presents itself: the name and icon people know it by.
enum AppBundle {
    /// The name the app gives itself, so a bundle on disk called claude.app reads as Claude Code.
    static func name(_ path: String) -> String {
        let info = Bundle(path: path)?.localizedInfoDictionary ?? Bundle(path: path)?.infoDictionary
        if let name = (info?["CFBundleDisplayName"] ?? info?["CFBundleName"]) as? String, !name.isEmpty { return name }
        let name = FileManager.default.displayName(atPath: path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    /// The app's own icon. Bundles without artwork, such as command-line tools, get the executable icon.
    @MainActor public static func icon(_ path: String) -> NSImage {
        let info = Bundle(path: path)?.infoDictionary
        let hasArtwork = info?["CFBundleIconFile"] != nil || info?["CFBundleIconName"] != nil
        return hasArtwork ? NSWorkspace.shared.icon(forFile: path) : tool
    }

    /// The icon macOS gives a command-line tool.
    @MainActor public static let tool = NSWorkspace.shared.icon(for: .unixExecutable)
}
