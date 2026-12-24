import Foundation

/// The project behind a folder something is working in, so a dev server reads as the project it's for.
struct Workplace: Hashable, Sendable {
    let root: String
    /// What to call it: the project's folder, with the one around it when the name alone says little. Temporary ones have
    /// names made for machines.
    let name: String

    /// Names that fit any project.
    private static let vague: Set<String> = [
        "api", "app", "build", "client", "copy", "demo", "dist", "docs", "example", "frontend", "out", "playground",
        "preview", "public", "server", "site", "src", "starter", "web", "www",
    ]
    private static let temporary = ["/private/tmp/", "/private/var/folders/", "/tmp/"]

    /// Nil when the folder isn't a project's: the home folder itself, one of its hidden folders or its Library, where
    /// apps and background services keep their own things, or anywhere outside it but for temporary folders.
    init?(
        folder: String, home: String = NSHomeDirectory(),
        exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    ) {
        let isTemporary = Self.temporary.contains { folder.hasPrefix($0) }
        guard isTemporary || folder.hasPrefix(home + "/") else { return nil }
        if isTemporary {
            root = folder
        } else {
            let first = folder.dropFirst(home.count + 1).prefix { $0 != "/" }
            guard !first.hasPrefix("."), first != "Library" else { return nil }
            // Up from the folder, but never as far as home: a home folder kept in git isn't a project.
            var folders: [String] = []
            var path = folder
            while path.count > home.count {
                folders.append(path)
                path = (path as NSString).deletingLastPathComponent
            }
            root =
                folders.first { exists($0 + "/.git") } ?? folders.first { exists($0 + "/package.json") } ?? folder
        }
        let last = (root as NSString).lastPathComponent
        let around = ((root as NSString).deletingLastPathComponent as NSString).lastPathComponent
        name =
            isTemporary
            ? "Temporary folder"
            : Self.short(Self.vague.contains(last.lowercased()) && !around.isEmpty ? "\(around)/\(last)" : last)
    }

    /// What a row fits, beside its value or button.
    private static let longest = 24

    /// A long name without the prefixes its projects share: "ACME-WEB-Shop" as "Shop".
    static func short(_ name: String) -> String {
        var name = Substring(name)
        while name.count > longest, let dash = name.firstIndex(of: "-") { name = name[name.index(after: dash)...] }
        return String(name)
    }

    var isTemporary: Bool { Self.temporary.contains { root.hasPrefix($0) } }
}
