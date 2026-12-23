import ConsoleKit
import Darwin
import Foundation
import Synchronization

/// Build output inside the user's own projects: installed packages and compiled files their tools make again.
///
/// A project's folder is full of things that can't be made again, so a build folder counts only with proof. The tool
/// that made it left its mark inside, what it's rebuilt from is in the project, and git ignores it and tracks nothing
/// in it. Projects without git can't prove the last part, so they're left out.
struct Project: Identifiable, Sendable {
    /// The top of the git repository.
    let root: URL
    /// Its idle build folders.
    var folders: [URL] = []
    var bytes: UInt64 = 0
    /// Why some of it can't be cleared now, such as "node is running here"; nil when all of it can.
    var inUse: String?
    var isInUse: Bool { inUse != nil }
    var id: String { root.path }

    /// What's running on this Mac: every program, and the JavaScript runtimes (dev servers) with the folder each
    /// works in, which read `node_modules` and `.next` while they run.
    struct Processes: Sendable {
        var programs: [String] = []
        var servers: [Server] = []

        struct Server: Sendable {
            let name: String
            let folder: String
        }
    }
}

extension Project {
    /// Not searched: macOS asks for permission to look in some, and the rest don't hold projects.
    private static let skipped: Set = [
        "Library", "Documents", "Desktop", "Downloads", "Movies", "Music", "Pictures", "Public", "Applications",
    ]
    private static let depth = 7

    /// Every project with build folders, largest first.
    static func all(in home: URL, processes: Processes = .now()) -> [Project] {
        guard let git else { return [] }
        var candidates: [URL] = []
        for top in children(of: home) where !skipped.contains(top.lastPathComponent) {
            find(in: top, depth: depth) { candidates.append($0) }
        }
        // Each folder on its own, all at once: checking and measuring them is nearly all of the time.
        let found = Mutex<[URL: Project]>([:])
        DispatchQueue.concurrentPerform(iterations: candidates.count) { [candidates] index in
            let folder = candidates[index]
            // What it's rebuilt from has to be inside the project, not just anywhere above it.
            guard let root = repository(of: folder, git: git), isBuildFolder(folder, upTo: root),
                isDisposable(folder, in: root, git: git)
            else { return }
            let user = usedBy(folder, in: root, processes)
            let bytes = user == nil ? idleSize(of: folder) : nil
            found.withLock {
                var project = $0[root] ?? Project(root: root)
                if let bytes {
                    project.folders.append(folder)
                    project.bytes += bytes
                } else {
                    project.inUse = user.map { "\($0) is running here" } ?? "Changed in the last few minutes"
                }
                $0[root] = project
            }
        }
        return found.withLock { $0.values }.map {
            var project = $0
            project.folders.sort { $0.path < $1.path }
            return project
        }.sorted { ($0.bytes, $1.id) > ($1.bytes, $0.id) }
    }

    /// Deletes its build folders, proving each one again first. Returns why something stayed, or nil when all of
    /// it went.
    func clear(in home: URL, processes: Processes = .now()) -> String? {
        guard let git = Self.git else { return "Git isn’t installed" }
        var stayed: String?
        for folder in folders {
            if let user = Self.usedBy(folder, in: root, processes) {
                stayed = "\(user) is running here"
                continue
            }
            guard Folder.isPlain(folder, in: home), Self.isBuildFolder(folder, upTo: root),
                Self.isDisposable(folder, in: root, git: git)
            else {
                stayed = "It changed, so it’s no longer safe to clear"
                continue
            }
            guard Self.idleSize(of: folder) != nil else {
                stayed = "Changed in the last few minutes"
                continue
            }
            do { try Folder.delete(folder) } catch { stayed = "macOS wouldn’t delete it" }
        }
        return stayed
    }

    // MARK: - Finding

    /// Hidden folders are skipped, except `.build`, which some projects keep several tools' output in.
    private static func find(in folder: URL, depth: Int, found: (URL) -> Void) {
        for child in children(of: folder, including: [".build", ".next"]) {
            if isBuildFolder(child, upTo: nil) {
                found(child)
            } else if depth > 0, child.lastPathComponent != "node_modules", child.lastPathComponent != ".next" {
                find(in: child, depth: depth - 1, found: found)
            }
        }
    }

    /// Real folders only, never links.
    private static func children(of folder: URL, including hidden: Set<String> = []) -> [URL] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey]
        let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? []
        return items.filter {
            guard !$0.lastPathComponent.hasPrefix(".") || hidden.contains($0.lastPathComponent),
                let values = try? $0.resourceValues(forKeys: Set(keys))
            else { return false }
            return values.isDirectory == true && values.isSymbolicLink == false && values.isPackage == false
        }
    }

    // MARK: - Proof

    /// Whether a tool made this folder and can make it again, by what's in it and beside it rather than by name
    /// alone. `root` limits how far up a lockfile may be; without it, any parent folder will do for now.
    static func isBuildFolder(_ folder: URL, upTo root: URL?) -> Bool {
        let parent = folder.deletingLastPathComponent()
        func has(_ name: String, in place: URL) -> Bool {
            FileManager.default.fileExists(atPath: place.appending(path: name).path)
        }
        switch folder.lastPathComponent {
        case "node_modules":
            // The lockfile says exactly what to install again. In a workspace it's further up.
            guard has("package.json", in: parent) else { return false }
            var place = parent
            while place.path.count > 1 {
                if lockfiles.contains(where: { has($0, in: place) }) { return true }
                if let root, place.path == root.path { return false }
                place.deleteLastPathComponent()
            }
            return false
        case ".next":
            return text(of: parent.appending(path: "package.json"))?.contains("\"next\"") == true
        case ".build" where has("Package.swift", in: parent):
            return has("workspace-state.json", in: folder)
        default:
            // Cargo's and Xcode's output can be called anything.
            if has(".rustc_info.json", in: folder) {
                return text(of: folder.appending(path: "CACHEDIR.TAG"))?.hasPrefix(cacheSignature) == true
            }
            if has("Build", in: folder),
                case let file = folder.appending(path: "info.plist"), isSmallFile(file),
                let info = NSDictionary(contentsOf: file),
                let workspace = info["WorkspacePath"] as? String
            {
                return FileManager.default.fileExists(atPath: workspace)
            }
            return false
        }
    }

    private static let lockfiles = ["package-lock.json", "pnpm-lock.yaml", "yarn.lock", "bun.lock", "bun.lockb"]
    /// How tools mark a folder as safe to delete (https://bford.info/cachedir).
    private static let cacheSignature = "Signature: 8a477f597d28d172789f06886806bc55"

    private static func text(of file: URL) -> String? {
        isSmallFile(file) ? try? String(contentsOf: file, encoding: .utf8) : nil
    }

    /// A real file of a sensible size, not a link: a project could point one at something endless, like `/dev/zero`.
    private static func isSmallFile(_ file: URL) -> Bool {
        let values = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        return values?.isRegularFile == true && values?.fileSize ?? .max < 4_000_000
    }

    /// Git ignores the folder, and nothing in it was committed anyway.
    private static func isDisposable(_ folder: URL, in root: URL, git: String) -> Bool {
        guard folder.path.hasPrefix(root.path + "/") else { return false }
        guard ask(git, in: root.path, "check-ignore", "-q", "--", folder.path) != nil,
            let tracked = ask(git, in: root.path, "ls-files", "-z", "--", folder.path)
        else { return false }
        return tracked.isEmpty
    }

    private static func repository(of folder: URL, git: String) -> URL? {
        let parent = folder.deletingLastPathComponent().path
        guard let output = ask(git, in: parent, "rev-parse", "--show-toplevel") else { return nil }
        let path = String(decoding: output, as: UTF8.self).trimmingCharacters(in: .newlines)
        return path.isEmpty ? nil : URL(filePath: path, directoryHint: .isDirectory)
    }

    /// Asks git about a project without trusting it. A repository's own settings can name commands for git to run, to
    /// watch files or to fetch what's missing, and one can hide inside another as plain files, so a clone brings it
    /// along. So: no file watcher, no fetching, and no repository that isn't a normal `.git`.
    private static func ask(_ git: String, in folder: String, _ question: String...) -> Data? {
        Command.run(
            git, ["-C", folder, "-c", "core.fsmonitor=false", "-c", "safe.bareRepository=explicit"] + question,
            environment: ["GIT_NO_LAZY_FETCH": "1", "GIT_ALLOW_PROTOCOL": "", "GIT_OPTIONAL_LOCKS": "0"])
    }

    /// Git itself, not `/usr/bin/git`, which offers to install developer tools when there are none.
    private static let git = [
        "/Library/Developer/CommandLineTools/usr/bin/git",
        "/Applications/Xcode.app/Contents/Developer/usr/bin/git",
        "/opt/homebrew/bin/git",
    ].first { FileManager.default.isExecutableFile(atPath: $0) }

    /// A repository inside `node_modules` is someone's work in progress, not an installed package.
    private static func idleSize(of folder: URL) -> UInt64? {
        let isPackages = folder.lastPathComponent == "node_modules"
        return Folder.idleSize(of: folder) { isPackages && $0.lastPathComponent == ".git" }
    }

    /// What's using the folder: a program running from inside it, such as a built app, or for packages and Next.js
    /// output, a dev server working in the project. An agent or a terminal open in the project doesn't count:
    /// sitting there uses nothing, and a build under way shows as files just changed.
    static func usedBy(_ folder: URL, in root: URL, _ processes: Processes) -> String? {
        if let program = processes.programs.first(where: { $0.hasPrefix(folder.path + "/") }) {
            return (program as NSString).lastPathComponent
        }
        guard ["node_modules", ".next"].contains(folder.lastPathComponent) else { return nil }
        return processes.servers.first { $0.folder == root.path || $0.folder.hasPrefix(root.path + "/") }?.name
    }
}

extension Project.Processes {
    /// What runs a dev server.
    private static let runtimes: Set = ["node", "bun", "deno"]

    static func now() -> Project.Processes {
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let found = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        var processes = Project.Processes()
        for pid in pids.prefix(max(found, 0)) where pid > 0 {
            var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
            guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { continue }
            let path = String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            processes.programs.append(path)
            let name = (path as NSString).lastPathComponent
            guard runtimes.contains(name) else { continue }
            var info = proc_vnodepathinfo()
            let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { continue }
            let folder = withUnsafeBytes(of: &info.pvi_cdir.vip_path) {
                String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
            }
            if !folder.isEmpty { processes.servers.append(Server(name: name, folder: folder)) }
        }
        return processes
    }
}
