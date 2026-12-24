import ConsoleKit
import Foundation

/// A dev server: something a person or an agent started from a project, with a port open. Everything else holding a
/// port, such as an app or a background service, is a `Holder`, and isn't Console's to stop.
struct Server: Identifiable, Sendable {
    let process: Running
    let project: Workplace
    /// What it runs, such as "Vite".
    let tool: String
    let ports: [Int]
    /// What it shows in a browser.
    let page: Page?
    let bytes: UInt64
    /// Something is connected to it now, such as a browser tab; nil when that couldn't be read.
    let isConnected: Bool?
    /// When something was last seen connected. A page that asks now and then isn't connected in between.
    var lastUsed: Date?
    /// The agent that started it, if one did.
    let agent: Agent?

    var id: String { "server.\(process.pid).\(process.started.timeIntervalSince1970)" }

    struct Agent: Equatable, Sendable {
        let name: String
        /// Whether the session that started it is still open; nil when there's no telling.
        let isOpen: Bool?
    }

    /// Long enough that whoever started it would have opened it by now.
    private static let settled: TimeInterval = 60 * 60

    /// Worth closing: nothing is connected or was lately, and it's been open for a while or whoever started it is gone.
    func isUnused(at now: Date = .now) -> Bool {
        guard isConnected == false else { return false }
        if let lastUsed, now.timeIntervalSince(lastUsed) < Self.settled { return false }
        return agent?.isOpen == false || now.timeIntervalSince(process.started) >= Self.settled
    }

    // MARK: - Finding them

    struct Found: Sendable {
        var servers: [Server] = []
        var holders: [Holder] = []
    }

    /// What finding them needs to ask macOS, so tests can answer instead.
    struct Questions: Sendable {
        var folder: @Sendable (Running) -> Workplace? = {
            Processes.folder(of: $0.pid).flatMap { Workplace(folder: $0) }
        }
        /// Where something without a project keeps its things, such as `~/.claude-mem`.
        var home: @Sendable (Running) -> String? = { Processes.folder(of: $0.pid) }
        var launch: @Sendable (Running) -> Launch = { $0.launch }
        var bytes: @Sendable (Running) -> UInt64 = { Processes.memory(of: $0.pid) ?? 0 }
        /// Nothing runs under this number.
        var isFree: @Sendable (pid_t) -> Bool = { Running.isFree($0) }
    }

    /// `services` are the processes macOS itself keeps running for the user, and `peeks` Console's own ends of the
    /// connections it has open.
    static func find(
        in family: Family, services: Set<pid_t>, peeks: Set<Int> = [], asking: Questions = Questions()
    ) -> Found {
        var found = Found()
        var candidates: [pid_t: Workplace] = [:]
        var holders: [Holder.Source: Holder] = [:]

        func hold(_ source: Holder.Source, _ process: Running, page: Page? = nil) {
            let ports = shown(process.ports, hidesTemporary: true)
            guard !ports.isEmpty else { return }
            var holder = holders[source] ?? Holder(source: source)
            holder.ports.formUnion(ports)
            if let page, page.port < holder.page?.port ?? .max { holder.page = page }
            holders[source] = holder
        }

        for process in family.members.values where !process.ports.isEmpty && !Processes.isSimulator(process.path) {
            // Python comes as an app inside a framework, but nobody opens it as one.
            if let app = Processes.app(at: process.path), !app.contains(".framework/") {
                hold(.app(app), process)
            } else if isPartOfMacOS(process.path) || isAgent(process, asking.launch) {
                hold(.service((process.path as NSString).lastPathComponent), process)
            } else if let project = asking.folder(process), isServer(process, for: project, asking.launch),
                !isService(process, in: family, services)
            {
                candidates[process.pid] = project
            } else {
                let source = source(of: process, in: family, asking)
                // What a runtime runs can have a page, such as a project kept running. A database or an app doesn't.
                let page =
                    source.isApp || runtime(process.path) == nil
                    ? nil : Page(of: process, in: family, launch: asking.launch)
                hold(source, process, page: page)
            }
        }

        for (pid, project) in candidates {
            guard let process = family.members[pid] else { continue }
            // A server that started another one for the same project speaks for both.
            if family.ancestors(of: pid).contains(where: { candidates[$0.pid]?.root == project.root }) { continue }
            // One of another project speaks for itself, along with what it started.
            let others = Set(candidates.filter { $0.value.root != project.root }.keys)
            let started = family.descendants(of: pid).filter { child in
                let line = [child] + family.ancestors(of: child.pid).prefix { $0.pid != pid }
                return !line.contains { others.contains($0.pid) }
            }
            let whole = [process] + started
            let ports = whole.reduce(into: Set<Int>()) { $0.formUnion($1.ports) }
            let isConnected = whole.contains {
                $0.connections.contains { ports.contains($0.port) && !peeks.contains($0.other) }
            }
            found.servers.append(
                Server(
                    process: process, project: project,
                    tool: tool(asking.launch(process).arguments, path: process.path), ports: shown(ports),
                    page: Page(of: process, and: started, in: family, launch: asking.launch),
                    bytes: whole.reduce(0) { $0 + asking.bytes($1) },
                    isConnected: isConnected ? true : whole.allSatisfy(\.isReadable) ? false : nil,
                    agent: agent(around(process, in: family, asking.launch), started: process, in: family, asking)))
        }
        found.servers.sort { ($0.bytes, $1.process.pid) > ($1.bytes, $0.process.pid) }
        found.holders = holders.values.sorted { ($0.ports.min() ?? 0) < ($1.ports.min() ?? 0) }
        return found
    }

    /// The app that started it, or the name closest to what people know it by.
    private static func source(of process: Running, in family: Family, _ asking: Questions) -> Holder.Source {
        if let project = asking.folder(process) { return .service(project.name) }
        if let app = family.ancestors(of: process.pid).lazy.compactMap({ Processes.app(at: $0.path) }).first {
            return .app(app)
        }
        let folder = asking.home(process) ?? "/"
        let name = (folder as NSString).lastPathComponent.drop { $0 == "." }
        return .service(folder == "/" || folder == NSHomeDirectory() ? tool([], path: process.path) : String(name))
    }

    /// macOS hands these out for a moment's use; nobody picks one, so they only show when there's no other.
    private static let temporaryPorts = 49152

    static func shown(_ ports: Set<Int>, hidesTemporary: Bool = false) -> [Int] {
        let picked = ports.filter { $0 < temporaryPorts }
        return (picked.isEmpty && !hidesTemporary ? ports : picked).sorted()
    }

    private static func isPartOfMacOS(_ path: String) -> Bool {
        ["/System/", "/usr/libexec/", "/usr/sbin/", "/Library/Apple/"].contains(where: path.hasPrefix)
    }

    /// Coding agents open ports for themselves, from inside a project. Stopping one would end its session.
    private static func isAgent(_ process: Running, _ launch: (Running) -> Launch) -> Bool {
        let names: Set<String> = ["claude", "codex", "gemini", "cursor-agent", "opencode"]
        if process.path.contains("/claude/versions/") { return true }
        if names.contains((process.path as NSString).lastPathComponent) { return true }
        // Installed with npm, they run as Node, with the agent as what it runs.
        let launch = launch(process)
        return launch.script.map(names.contains) == true
            || launch.arguments.first.map { names.contains(($0 as NSString).lastPathComponent) } == true
            || launch.arguments.contains {
                $0.contains("/@openai/codex/") || $0.contains("/@anthropic-ai/claude-code/")
            }
    }

    /// Only what runs a project's own code: a runtime, or something built or installed inside the project. A tunnel or
    /// a database started from the same folder isn't. Without its arguments there's no ruling out an agent.
    private static func isServer(_ process: Running, for project: Workplace, _ launch: (Running) -> Launch) -> Bool {
        guard !launch(process).arguments.isEmpty else { return false }
        return runtime(process.path) != nil || process.path.hasPrefix(project.root + "/")
    }

    private static func runtime(_ path: String) -> String? {
        let runtimes = [
            "node": "Node", "bun": "Bun", "deno": "Deno", "python": "Python", "ruby": "Ruby", "php": "PHP",
            "java": "Java", "hugo": "Hugo",
        ]
        return runtimes[String((path as NSString).lastPathComponent.lowercased().prefix { !$0.isNumber && $0 != "." })]
    }

    /// Started by macOS, which starts it again when it ends.
    private static func isService(_ process: Running, in family: Family, _ services: Set<pid_t>) -> Bool {
        services.contains(process.pid) || family.ancestors(of: process.pid).contains { services.contains($0.pid) }
    }

    /// Some servers write over the mark an agent left on them, so what's around them is asked too, nearest first. An
    /// agent the server started itself says nothing about who started the server.
    private static func around(_ server: Running, in family: Family, _ launch: (Running) -> Launch) -> [Launch] {
        let own = family.descendants(of: server.pid).filter { child in
            let line = [child] + family.ancestors(of: child.pid).prefix { $0.pid != server.pid }
            return !line.contains { isAgent($0, launch) }
        }
        return ([server] + family.ancestors(of: server.pid) + own).map(launch)
    }

    /// Agents leave their mark on what they start.
    private static func agent(
        _ launches: [Launch], started server: Running, in family: Family, _ asking: Questions
    ) -> Agent? {
        if let pid = launches.lazy.compactMap({ $0.agent["CLAUDE_PID"] }).first.flatMap({ pid_t($0) }) {
            // Its number can be given to something else once it has closed.
            let isOpen = family.members[pid].map { $0.started <= server.started && isAgent($0, asking.launch) }
            return Agent(name: "Claude Code", isOpen: isOpen ?? (asking.isFree(pid) ? false : nil))
        }
        if launches.contains(where: { $0.agent["CLAUDECODE"] != nil }) {
            return Agent(name: "Claude Code", isOpen: nil)
        }
        return launches.contains { $0.agent["CODEX_THREAD_ID"] != nil } ? Agent(name: "Codex", isOpen: nil) : nil
    }

    /// What it runs, from its arguments.
    static func tool(_ arguments: [String], path: String) -> String {
        let known = [
            ("vite", "Vite"), ("next", "Next.js"), ("astro", "Astro"), ("wrangler", "Wrangler"), ("expo", "Expo"),
            ("http.server", "Python file server"), ("storybook", "Storybook"), ("nuxt", "Nuxt"), ("convex", "Convex"),
            ("webpack", "webpack"), ("remotion", "Remotion"), ("serve", "Serve"),
        ]
        for argument in arguments.prefix(4) {
            let words = argument.lowercased().split { "/ -".contains($0) }.map(String.init)
            if let tool = known.first(where: { name, _ in words.contains { $0 == name || $0 == name + ".js" } }) {
                return tool.1
            }
        }
        return runtime(path) ?? (path as NSString).lastPathComponent
    }

    // MARK: - Stopping one

    private static let patience: Duration = .seconds(6)

    /// Asks it to end and never forces it. Only the server itself: what it started ends with it, and anything that
    /// doesn't, such as an agent or a browser, isn't Console's to end. False when it's still there after a while.
    func stop() async -> Bool {
        if process.hasEnded { return true }
        // Checked right before, since its number may belong to something else by now.
        guard process.isStillRunning else { return false }
        kill(process.pid, SIGTERM)
        return await Self.wait { process.hasEnded }
    }

    private static func wait(until isDone: () -> Bool) async -> Bool {
        let end = ContinuousClock.now + patience
        while !isDone() {
            guard ContinuousClock.now < end else { return false }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return true
    }
}

/// An app or a background service with a port open, listed so a taken port is never a mystery.
struct Holder: Identifiable, Sendable {
    enum Source: Hashable, Sendable {
        /// The app bundle's path.
        case app(String)
        case service(String)

        var isApp: Bool { if case .app = self { true } else { false } }
    }

    let source: Source
    var ports: Set<Int> = []
    /// What it shows in a browser, when it could be a page.
    var page: Page?
    var id: String { "holder.\(source)" }
}
