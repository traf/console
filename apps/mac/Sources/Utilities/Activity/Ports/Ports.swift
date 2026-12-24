import AppKit
import ConsoleKit
import Observation

/// Dev servers by project and port. The ones nothing uses come first, to look at or stop from their row. It looks only
/// while the panel is open, and never stops anything by itself.
@MainActor
@Observable
final class Ports {
    private var found: Server.Found?
    /// What's being stopped, by row.
    private var stopping: Set<String> = []
    private var error: String?
    @ObservationIgnored private var refresh: Task<Void, Never>?
    /// When each server was last seen with something connected.
    @ObservationIgnored private var used: [String: Date] = [:]
    /// Pages on their way to the browser.
    @ObservationIgnored private var opening: Set<URL> = []
    /// Counts looks, so a slow one never replaces what a later one found.
    @ObservationIgnored private var looks = 0
    @ObservationIgnored private var shown = 0
    @ObservationIgnored private var apps: [String: (name: String, icon: NSImage)] = [:]
    private static let interval = Duration.seconds(3)
    private static let topUnused = 5
    private static let doubleClick = Duration.seconds(1)

    // MARK: - What the panel shows

    var ranking: Ranking {
        guard let found else { return Ranking(title: "Ports", length: 1, entries: []) }
        let unused = found.servers.filter { $0.isUnused() }
        return Ranking(title: "Ports", entries: unused.prefix(Self.topUnused).map(row) + [all(found, unused: unused)])
    }

    var notices: [Notice] { error.map { [Notice($0)] } ?? [] }

    /// Every open port: servers first, the unused ones on top, then what holds the rest.
    private func all(_ found: Server.Found, unused: [Server]) -> Ranking.Entry {
        let ids = Set(unused.map(\.id))
        let rows = (unused + found.servers.filter { !ids.contains($0.id) }).map(row) + found.holders.map(row)
        return Ranking.Entry(
            id: "All ports", glyph: .icon(.plug), title: "All ports", value: "\(rows.count)",
            items: Ranking(title: "All ports", entries: rows, empty: "No open ports"))
    }

    private func row(_ server: Server) -> Ranking.Entry {
        // Someone may be counting on it: an open tab, or the agent that started it.
        let confirmation = server.isConnected == true ? "Stop anyway?" : server.agent?.isOpen == true ? "Sure?" : nil
        return Ranking.Entry(
            id: server.id, glyph: .icon(.window), title: server.project.name, detail: Self.detail(server),
            value: Bytes.text(server.bytes, unit: .memory), info: Self.info(server),
            action: Action("Stop", confirmation: confirmation) { [self] in
                stop(server.id, problem: "\(server.project.name) didn’t stop. Stop it where it was started") {
                    await server.stop()
                }
            }, peek: server.page.map(peek), isBusy: stopping.contains(server.id))
    }

    private func row(_ holder: Holder) -> Ranking.Entry {
        let ports = Self.text(holder.ports.sorted())
        switch holder.source {
        case .app(let path):
            let app = apps[path] ?? (AppBundle.name(path), AppBundle.icon(path))
            apps[path] = app
            return Ranking.Entry(
                id: holder.id, glyph: .app(app.icon), title: app.name, detail: ports, value: "App",
                info: Self.everyPort(holder.ports.sorted()))
        case .service(let name):
            return Ranking.Entry(
                id: holder.id, glyph: .icon(.settingsSliderHor), title: name, detail: ports, value: "Service",
                info: ["Runs in the background.", "Stop it from the app or tool that set it up."]
                    .joined(separator: "\n\n") + (Self.everyPort(holder.ports.sorted()).map { "\n\n\($0)" } ?? ""),
                peek: holder.page.map(peek))
        }
    }

    // MARK: - Words

    nonisolated static func detail(_ server: Server, at now: Date = .now) -> String {
        let ports = text(server.ports)
        if server.isConnected == true { return "\(ports), in use" }
        if server.isUnused(at: now), server.agent?.isOpen == false, let agent = server.agent {
            return server.ports.count > 1 ? "\(ports), left open" : "\(ports), left by \(agent.name)"
        }
        // Two numbers leave no room beside the row's buttons. The info says how long.
        if server.isUnused(at: now), server.ports.count > 1 { return "\(ports), unused" }
        let age = age(server.process.started, at: now)
        return server.isUnused(at: now) ? "\(ports), unused, open \(age)" : "\(ports), open \(age)"
    }

    nonisolated static func info(_ server: Server, at now: Date = .now) -> String {
        let folder = server.project.isTemporary ? "a temporary folder" : abbreviated(server.project.root)
        var story = "Started \(age(server.process.started, at: now)) ago"
        if let agent = server.agent {
            story += " by \(agent.name)"
            if let isOpen = agent.isOpen {
                story += isOpen ? ", in a session that’s still open" : ", in a session that has closed"
            }
        }
        let use =
            switch server.isConnected {
            case true?: "Something is connected to it now."
            case false?: "Nothing is connected to it now."
            case nil: "macOS doesn’t say whether anything is connected to it."
            }
        return ["\(server.tool) in \(folder)", "\(story).", use, everyPort(server.ports)].compactMap(\.self)
            .joined(separator: "\n\n")
    }

    private nonisolated static func abbreviated(_ path: String) -> String {
        (path as NSString).abbreviatingWithTildeInPath
    }

    /// "Port 3000", "Ports 3210 & 3211" or "Ports 3030 & 10 more".
    nonisolated static func text(_ ports: [Int]) -> String {
        switch ports.count {
        case 0: "No port"
        case 1: "Port \(ports[0])"
        case 2: "Ports \(ports[0]) & \(ports[1])"
        default: "Ports \(ports[0]) & \(ports.count - 1) more"
        }
    }

    /// The ones a row has no room for, so a taken port is never a mystery.
    nonisolated static func everyPort(_ ports: [Int]) -> String? {
        ports.count > 2 ? "Ports \(ports.map(String.init).joined(separator: ", "))" : nil
    }

    nonisolated static func age(_ start: Date, at now: Date = .now) -> String {
        let minutes = max(Int(now.timeIntervalSince(start) / 60), 1)
        if minutes < 60 { return "\(minutes) min" }
        if minutes < 48 * 60 { return "\(minutes / 60) hr" }
        return "\(minutes / (24 * 60)) days"
    }

    // MARK: - Reading and stopping

    var isIdle: Bool { stopping.isEmpty }

    func panelDidOpen() {
        refresh?.cancel()
        error = nil
        refresh = Task { [weak self] in
            while !Task.isCancelled {
                await self?.sample()
                try? await Task.sleep(for: Self.interval)
            }
        }
    }

    func panelDidClose() {
        refresh?.cancel()
        refresh = nil
    }

    private func sample() async {
        looks += 1
        let look = looks
        let new = await Task.detached(priority: .utility) { () -> Server.Found? in
            // Without knowing what macOS keeps running, nothing here is safe to offer, so the last look stays.
            guard let services = Self.services() else { return nil }
            let all = Running.all(), family = Family(all)
            return Server.find(in: family, services: services, peeks: Running.peeks(in: all))
        }.value
        guard !Task.isCancelled, look > shown, var servers = new else { return }
        shown = look
        for server in servers.servers where server.isConnected == true { used[server.id] = .now }
        used = used.filter { id, _ in servers.servers.contains { $0.id == id } }
        for index in servers.servers.indices { servers.servers[index].lastUsed = used[servers.servers[index].id] }
        found = servers
    }

    /// The processes macOS keeps running for the user. Apps are on its list too, under a name of their own.
    /// Nil when it couldn't be read.
    private nonisolated static func services() -> Set<pid_t>? {
        guard let output = Command.run("/bin/launchctl", ["list"], limit: .seconds(5)) else { return nil }
        return parse(String(decoding: output, as: UTF8.self))
    }

    nonisolated static func parse(_ output: String) -> Set<pid_t> {
        Set(
            output.split(separator: "\n").compactMap { line in
                let columns = line.split(separator: "\t")
                guard columns.count == 3, !columns[2].hasPrefix("application.") else { return nil }
                return pid_t(columns[0])
            })
    }

    private func peek(_ page: Page) -> Peek { Peek(url: page.url, open: open(page)) { page.isOpen } }

    /// In the user's own browser, whichever that is. A double click opens it once.
    private func open(_ page: Page) -> Action {
        Action("Open in browser") { [self] in
            guard opening.insert(page.url).inserted else { return }
            error = nil
            Task {
                defer { opening.remove(page.url) }
                do {
                    guard await Task.detached(operation: { page.isOpen }).value else {
                        throw Problem("Port \(page.port) closed. Start its server again")
                    }
                    _ = try await NSWorkspace.shared.open(page.url, configuration: .init())
                    try? await Task.sleep(for: Self.doubleClick)
                } catch {
                    Log.panel.error("Couldn't open a server's page: \(error, privacy: .public)")
                    self.error = Problem.text(for: error, or: "Port \(page.port) didn’t open. Try again")
                }
            }
        }
    }

    /// Looked at again right after, so the list never claims something stopped that didn't.
    private func stop(_ row: String, problem: String, _ work: @escaping @Sendable () async -> Bool) {
        guard stopping.insert(row).inserted else { return }
        error = nil
        Task {
            let isDone = await Task.detached(priority: .userInitiated) { await work() }.value
            // The panel looks again by itself when it opens.
            if refresh != nil { await sample() }
            if !isDone { error = problem }
            stopping.remove(row)
        }
    }
}
