import Foundation
import Testing

@testable import Storage

/// What Storage may delete and what it must never touch, on a made-up home folder.
struct JunkTests {
    private let home: URL
    private let outside: URL

    private var apps: Junk.Apps {
        var apps = Junk.Apps()
        apps.isInstalled = { !["com.gone.app", "llama.cpp"].contains($0) }
        apps.isRunning = { $0 == "com.running.app" }
        return apps
    }

    init() throws {
        let base = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
        home = base.appending(path: "junk-\(UUID().uuidString)")
        outside = base.appending(path: "junk-outside-\(UUID().uuidString)")
        try add("precious", in: outside)
    }

    private func add(_ path: String, in base: URL? = nil, age: TimeInterval = 86_400) throws {
        let file = (base ?? home).appending(path: path)
        let files = FileManager.default
        try files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(count: 2_000_000).write(to: file)
        // Its folder too, which counts as just changed otherwise.
        for path in [file.path, file.deletingLastPathComponent().path] {
            try files.setAttributes([.modificationDate: Date.now - age], ofItemAtPath: path)
        }
    }

    private func has(_ path: String) -> Bool { FileManager.default.fileExists(atPath: home.appending(path: path).path) }

    private func removeAll() {
        try? FileManager.default.removeItem(at: home)
        try? FileManager.default.removeItem(at: outside)
    }

    @Test func clearsOnlyCachesOfIdleInstalledApps() throws {
        defer { removeAll() }
        let kept = [
            "com.running.app", "com.gone.app", "com.apple.thing", "com.nssurge.surge-mac", "ms-playwright", "llama.cpp",
        ]
        for name in kept + ["com.idle.app"] { try add("Library/Caches/\(name)/a") }
        try add("Library/Caches/com.recent.app/a", age: 30)
        #expect(Junk.caches.read(in: home, apps: apps).bytes < 3_000_000)
        #expect(Junk.caches.clear(in: home, apps: apps))
        #expect(!has("Library/Caches/com.idle.app"))
        for name in kept + ["com.recent.app"] { #expect(has("Library/Caches/\(name)/a"), "\(name)") }
    }

    @Test func neverFollowsLinks() throws {
        defer { removeAll() }
        try add("Library/Caches/com.idle.app/a")
        try FileManager.default.createSymbolicLink(
            at: home.appending(path: "Library/Caches/com.linked.app"), withDestinationURL: outside)
        _ = Junk.caches.clear(in: home, apps: apps)
        #expect(has("Library/Caches/com.linked.app/precious"))
    }

    @Test func leavesBuildsWhileXcodeRuns() throws {
        defer { removeAll() }
        try add("Library/Developer/Xcode/DerivedData/x/a")
        try add("Library/Developer/Xcode/Archives/a")
        var busy = apps
        busy.isRunning = { $0 == "com.apple.dt.Xcode" }
        #expect(Junk.xcode.read(in: home, apps: busy).isInUse)
        _ = Junk.xcode.clear(in: home, apps: busy)
        #expect(has("Library/Developer/Xcode/DerivedData/x/a"))
        #expect(Junk.xcode.clear(in: home, apps: apps))
        #expect(!has("Library/Developer/Xcode/DerivedData"))
        #expect(has("Library/Developer/Xcode/Archives/a"))
    }

    @Test func clearsOnlyNamedPackageFolders() throws {
        defer { removeAll() }
        for path in [".npm/_cacache/a", ".npm/_logs/a", "Library/Caches/pip/a"] { try add(path) }
        try add("Library/Caches/Homebrew/a", age: 60)
        #expect(Junk.packages.clear(in: home, apps: apps))
        #expect(!has(".npm/_cacache") && !has("Library/Caches/pip"))
        #expect(has(".npm/_logs/a") && has("Library/Caches/Homebrew/a"))
    }
}
