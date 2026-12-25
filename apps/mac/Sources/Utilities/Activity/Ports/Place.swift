import Foundation

/// The project a server runs in, and where inside it.
struct Place: Sendable, Equatable {
    let project: String
    /// Such as "apps/web". Nil at the project's top.
    let inside: String?

    /// Folders macOS asks permission for. They're never looked into, so their own name has to do.
    private static let guarded: Set<String> = ["Documents", "Desktop", "Downloads", "Movies", "Music", "Pictures"]

    /// The project is the closest folder with a repository, or `folder` itself. Nil outside the user's own folders,
    /// where databases and the like run and the folder says less than their name.
    init?(
        _ folder: String, home: String = NSHomeDirectory(),
        hasRepository: (String) -> Bool = { FileManager.default.fileExists(atPath: $0 + "/.git") }
    ) {
        guard folder.hasPrefix(home + "/") else { return nil }
        let parts = folder.dropFirst(home.count).split(separator: "/").map(String.init)
        guard let first = parts.first, let last = parts.last, first != "Library", !first.hasPrefix(".") else {
            return nil
        }
        let top =
            Self.guarded.contains(first)
            ? nil
            : parts.indices.reversed().first { hasRepository(home + "/" + parts[...$0].joined(separator: "/")) }
        project = top.map { parts[$0] } ?? last
        inside = top.flatMap { $0 == parts.endIndex - 1 ? nil : parts[($0 + 1)...].joined(separator: "/") }
    }
}
