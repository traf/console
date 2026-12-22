import AppKit

/// Files that come back by themselves when they're needed again. Only folders known to be safe are listed, never
/// "everything in Caches except…": apps keep models, browsers and whole environments there too.
enum Junk: CaseIterable, Sendable {
    case caches, packages, xcode

    /// What a category holds now: how much can go, and whether something is using the rest.
    struct Reading: Sendable {
        var bytes: UInt64 = 0
        var isInUse = false
    }

    /// Whether an app is installed and running, looked up by bundle ID. Replaceable, to try this on made-up folders.
    struct Apps: Sendable {
        var isInstalled: @Sendable (String) -> Bool = {
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil
        }
        /// Helpers count too: they're named after their app.
        var isRunning: @Sendable (String) -> Bool = { id in
            NSWorkspace.shared.runningApplications.contains {
                guard let running = $0.bundleIdentifier else { return false }
                return running == id || running.hasPrefix(id + ".")
            }
        }
    }

    private static let xcodeID = "com.apple.dt.Xcode"
    /// Named after an app, but holding data it doesn't rebuild.
    private static let kept: Set = ["com.nssurge.surge-mac"]
    private static let packageCaches = [
        ".npm/_cacache",
        "Library/Caches/CocoaPods",
        "Library/Caches/Homebrew",
        "Library/Caches/go-build",
        "Library/Caches/node-gyp",
        "Library/Caches/org.swift.swiftpm",
        "Library/Caches/pip",
    ]

    /// Whether this Mac has any of it, so nobody sees rows for tools they don't use.
    func exists(in home: URL) -> Bool { self == .caches || !folders(in: home, apps: Apps()).isEmpty }

    func read(in home: URL, apps: Apps = Apps()) -> Reading {
        var reading = Reading()
        for folder in folders(in: home, apps: apps) {
            if let bytes = idleSize(of: folder, apps: apps) { reading.bytes += bytes } else { reading.isInUse = true }
        }
        return reading
    }

    /// Deletes what's idle right now, checking each folder again first. Returns whether everything it tried went.
    func clear(in home: URL, apps: Apps = Apps()) -> Bool {
        var isComplete = true
        for folder in folders(in: home, apps: apps) where idleSize(of: folder, apps: apps) != nil {
            do { try Folder.delete(folder) } catch { isComplete = false }
        }
        return isComplete
    }

    private func folders(in home: URL, apps: Apps) -> [URL] {
        let candidates: [URL]
        switch self {
        case .caches:
            let caches = home.appending(path: "Library/Caches")
            let names = (try? FileManager.default.contentsOfDirectory(atPath: caches.path)) ?? []
            // Only folders named after an installed app, so there's someone to ask whether it's in use. Apple's are
            // macOS's to manage.
            candidates = names.filter {
                $0.contains(".") && !$0.hasPrefix("com.apple.") && !Self.kept.contains($0) && apps.isInstalled($0)
                    && !apps.isRunning($0)
            }.map { caches.appending(path: $0) }
        case .xcode: candidates = [home.appending(path: "Library/Developer/Xcode/DerivedData")]
        case .packages: candidates = Self.packageCaches.map { home.appending(path: $0) }
        }
        return candidates.filter { Folder.isPlain($0, in: home) }
    }

    private func idleSize(of folder: URL, apps: Apps) -> UInt64? {
        self == .xcode && apps.isRunning(Self.xcodeID) ? nil : Folder.idleSize(of: folder)
    }
}
