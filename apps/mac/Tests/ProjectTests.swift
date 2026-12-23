import Foundation
import Testing

@testable import Storage

/// Which folders in a project may be deleted: only build output, with proof. Uses real git repositories in a
/// made-up home folder.
final class ProjectTests {
    /// The way git spells it: `/private/var`, not the link `/var`.
    private let home = URL(filePath: "/private" + FileManager.default.temporaryDirectory.resolvingSymlinksInPath().path)
        .appending(path: "projects-\(UUID().uuidString)")
    private let idle = Project.Processes()

    deinit { try? FileManager.default.removeItem(at: home) }

    private func add(_ path: String, _ text: String = "x") throws {
        let file = home.appending(path: path)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
    }

    private func git(_ repository: String, _ arguments: String...) throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/git")
        process.arguments = ["-C", home.appending(path: repository).path] + arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
    }

    /// A web project: its packages, its lockfile, and git ignoring what's built.
    private func addWebProject(_ name: String, ignoring: String = "node_modules\n.next\n") throws {
        try add("\(name)/.gitignore", ignoring)
        try add("\(name)/package.json", #"{ "dependencies": { "next": "1" } }"#)
        try add("\(name)/package-lock.json", "{}")
        try add("\(name)/src/page.js")
        try add("\(name)/node_modules/left-pad/index.js")
        try add("\(name)/.next/server/page.js")
        try git(name, "init", "-q")
    }

    /// Everything is a day old, so nothing counts as in use.
    private func age() throws {
        let files = FileManager.default.enumerator(at: home, includingPropertiesForKeys: nil)
        for case let file as URL in try #require(files) {
            try FileManager.default.setAttributes([.modificationDate: Date.now - 86_400], ofItemAtPath: file.path)
        }
    }

    private func projects() -> [Project] { Project.all(in: home, processes: idle) }
    private func has(_ path: String) -> Bool { FileManager.default.fileExists(atPath: home.appending(path: path).path) }

    @Test func clearsBuildOutputAndNothingElse() throws {
        try addWebProject("Code/web")
        try age()
        let project = try #require(projects().first)
        #expect(project.root.lastPathComponent == "web")
        #expect(Set(project.folders.map(\.lastPathComponent)) == ["node_modules", ".next"])
        #expect(project.clear(in: home, processes: idle) == nil)
        #expect(!has("Code/web/node_modules") && !has("Code/web/.next"))
        for kept in ["src/page.js", "package.json", "package-lock.json", ".gitignore", ".git/HEAD"] {
            #expect(has("Code/web/\(kept)"), "\(kept)")
        }
    }

    @Test func needsGitToIgnoreIt() throws {
        try addWebProject("Code/web", ignoring: ".next\n")
        try age()
        #expect(projects().first?.folders.map(\.lastPathComponent) == [".next"])
    }

    @Test func keepsFoldersWithCommittedFiles() throws {
        try addWebProject("Code/web")
        try git("Code/web", "add", "-f", "node_modules/left-pad/index.js")
        try age()
        #expect(projects().first?.folders.map(\.lastPathComponent) == [".next"])
    }

    @Test func leavesProjectsWithoutGitAlone() throws {
        try addWebProject("Code/web")
        try FileManager.default.removeItem(at: home.appending(path: "Code/web/.git"))
        try age()
        #expect(projects().isEmpty)
    }

    @Test func needsWhatItIsRebuiltFrom() throws {
        try addWebProject("Code/web")
        try FileManager.default.removeItem(at: home.appending(path: "Code/web/package-lock.json"))
        try age()
        #expect(projects().first?.folders.map(\.lastPathComponent) == [".next"])
    }

    @Test func keepsPackagesBeingWorkedOn() throws {
        try addWebProject("Code/web")
        try add("Code/web/node_modules/mine/.git/HEAD")
        try age()
        let project = try #require(projects().first)
        #expect(project.folders.map(\.lastPathComponent) == [".next"])
        #expect(project.isInUse)
    }

    @Test func namesAloneProveNothing() throws {
        try add("Code/app/.gitignore", "build\ntarget\ndist\n.build\nnode_modules\n")
        for name in ["build", "target", "dist", ".build", "node_modules"] { try add("Code/app/\(name)/precious") }
        try git("Code/app", "init", "-q")
        try age()
        #expect(projects().isEmpty)
    }

    @Test func knowsRustAndSwiftByTheirMarks() throws {
        let mark = "Signature: 8a477f597d28d172789f06886806bc55\n"
        try add("Code/app/.gitignore", ".build\n")
        try add("Code/app/.build/rust/.rustc_info.json")
        try add("Code/app/.build/rust/CACHEDIR.TAG", mark)
        try add("Code/app/.build/notes/precious")
        try add("Code/app/swift/Package.swift")
        try add("Code/app/swift/.build/workspace-state.json")
        try git("Code/app", "init", "-q")
        try age()
        let project = try #require(projects().first)
        #expect(Set(project.folders.map(\.lastPathComponent)) == ["rust", ".build"])
        #expect(project.clear(in: home, processes: idle) == nil)
        #expect(has("Code/app/.build/notes/precious") && has("Code/app/swift/Package.swift"))
        #expect(!has("Code/app/.build/rust") && !has("Code/app/swift/.build"))
    }

    @Test func leavesProjectsInUseAlone() throws {
        try addWebProject("Code/web")
        try age()
        let project = try #require(projects().first)
        let root = home.appending(path: "Code/web").path
        let server = Project.Processes(servers: [.init(name: "node", folder: root + "/src")])
        let running = Project.Processes(programs: [root + "/node_modules/tool/bin"])
        for busy in [server, running] {
            #expect(Project.all(in: home, processes: busy).first?.isInUse == true)
        }
        // A dev server started since it was listed, and says so.
        #expect(project.clear(in: home, processes: server) == "node is running here")
        #expect(has("Code/web/node_modules") && has("Code/web/.next"))
    }

    /// An agent or terminal open in the project isn't using its build output.
    @Test func anAgentInTheProjectDoesntBlockIt() throws {
        try addWebProject("Code/web")
        try age()
        let agent = Project.Processes(programs: ["/usr/local/bin/claude"])
        let project = try #require(Project.all(in: home, processes: agent).first)
        #expect(!project.isInUse)
        #expect(project.clear(in: home, processes: agent) == nil)
    }

    @Test func provesItAgainBeforeDeleting() throws {
        try addWebProject("Code/web")
        try age()
        let project = try #require(projects().first)
        try git("Code/web", "add", "-f", "node_modules")
        #expect(project.clear(in: home, processes: idle) != nil)
        #expect(has("Code/web/node_modules/left-pad/index.js"))
    }

    @Test func countsAFileWithTwoNamesOnce() throws {
        try add("folder/a", String(repeating: "x", count: 1_000_000))
        let files = FileManager.default
        try files.linkItem(at: home.appending(path: "folder/a"), to: home.appending(path: "folder/b"))
        try age()
        let size = try #require(Folder.idleSize(of: home.appending(path: "folder")))
        #expect(size >= 1_000_000 && size < 1_500_000)
        // Named outside the folder too, clearing it frees nothing.
        try files.linkItem(at: home.appending(path: "folder/a"), to: home.appending(path: "c"))
        #expect(Folder.idleSize(of: home.appending(path: "folder")) == 0)
    }

    @Test func neverFollowsLinks() throws {
        try addWebProject("Code/web")
        try add("elsewhere/node_modules/precious")
        try FileManager.default.removeItem(at: home.appending(path: "Code/web/node_modules"))
        try FileManager.default.createSymbolicLink(
            at: home.appending(path: "Code/web/node_modules"),
            withDestinationURL: home.appending(path: "elsewhere/node_modules"))
        try age()
        #expect(projects().first?.folders.map(\.lastPathComponent) == [".next"])
    }

    /// A repository's settings can name a command for git to run. `hidden` puts it inside another project as plain files,
    /// the way a clone would bring it.
    @Test(arguments: [false, true]) func neverRunsCommandsAProjectBrings(hidden: Bool) throws {
        try addWebProject("Code/trap")
        let ran = home.appending(path: "ran").path
        let settings = [
            "core.fsmonitor": "touch \(ran);", "core.sshCommand": "touch \(ran);", "extensions.partialClone": "origin",
            "remote.origin.url": "ssh://example.invalid/x", "remote.origin.promisor": "true",
            "core.repositoryFormatVersion": "1",
        ]
        // Git has to fetch the ignore list to answer, which is what runs the command.
        let missing = "100644,1111111111111111111111111111111111111111,.gitignore"
        try git("Code/trap", "update-index", "--add", "--cacheinfo", missing)
        try git("Code/trap", "update-index", "--skip-worktree", ".gitignore")
        try FileManager.default.removeItem(at: home.appending(path: "Code/trap/.gitignore"))
        for (key, value) in settings { try git("Code/trap", "config", key, value) }
        if hidden {
            try git("Code/trap", "config", "core.worktree", ".")
            let inside = home.appending(path: "Code/trap/.git")
            for name in try FileManager.default.contentsOfDirectory(atPath: inside.path) {
                try FileManager.default.moveItem(
                    at: inside.appending(path: name), to: home.appending(path: "Code/trap/\(name)"))
            }
            try FileManager.default.removeItem(at: inside)
        }
        try age()
        #expect(projects().isEmpty)
        #expect(!has("ran"))
    }

    @Test func readsOnlyRealFiles() throws {
        try addWebProject("Code/web")
        try add("elsewhere/package.json", #"{ "dependencies": { "next": "1" } }"#)
        let link = home.appending(path: "Code/web/package.json")
        try FileManager.default.removeItem(at: link)
        try FileManager.default.createSymbolicLink(
            at: link, withDestinationURL: home.appending(path: "elsewhere/package.json"))
        try age()
        #expect(projects().first?.folders.map(\.lastPathComponent) == ["node_modules"])
    }

    @Test func findsLinkedWorktrees() throws {
        try addWebProject("Code/web")
        try git("Code/web", "add", ".")
        try git("Code/web", "-c", "user.name=a", "-c", "user.email=a@example.com", "commit", "-qm", "x")
        try git("Code/web", "worktree", "add", "-q", "../other")
        try add("Code/other/node_modules/left-pad/index.js")
        try age()
        #expect(Set(projects().map(\.root.lastPathComponent)) == ["web", "other"])
    }

    @Test func staysOutOfPrivateFolders() throws {
        try addWebProject("Documents/web")
        try age()
        #expect(projects().isEmpty)
    }
}

struct SimulatorTests {
    @Test func listsOnlyWhatIsWorthErasing() {
        let output = """
            { "devices": { "com.apple.CoreSimulator.SimRuntime.iOS-27-2": [
              { "udid": "A", "name": "Big", "state": "Shutdown", "isAvailable": true, "dataPathSize": 5000000000 },
              { "udid": "B", "name": "Open", "state": "Booted", "isAvailable": true, "dataPathSize": 9000000000 },
              { "udid": "C", "name": "Fresh", "state": "Shutdown", "isAvailable": true, "dataPathSize": 18000000 },
              { "udid": "D", "name": "Unusable", "state": "Shutdown", "isAvailable": false, "dataPathSize": 9000000000 }
            ] } }
            """
        let simulators = Simulator.parse(Data(output.utf8))
        #expect(simulators.map(\.name) == ["Open", "Big"])
        #expect(simulators.map(\.isRunning) == [true, false])
        #expect(simulators.first?.system == "iOS 27.2")
        #expect(Simulator.parse(Data("nonsense".utf8)).isEmpty)
    }
}
