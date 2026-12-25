import ConsoleKit
import Observation

/// What the user has running on open ports, such as dev servers, and a way to kill each. A list in Activity.
@MainActor
@Observable
final class Ports {
    private var servers: [Server] = []
    /// Servers asked to end, until they leave the list or the wait runs out.
    private var killing: Set<String> = []
    @ObservationIgnored private var refreshing: Task<Void, Never>?
    private static let killWait = Duration.seconds(12)
    private static let interval = Duration.seconds(2)

    /// One row per server. Nil with none, or before the first reading, so the list only shows when there's something in it.
    var ranking: Ranking? {
        guard !servers.isEmpty else { return nil }
        let entries = servers.map { server in
            Ranking.Entry(
                id: server.id, glyph: .icon(.console), title: server.title, detail: server.detail,
                value: Server.text(server.shownPorts),
                more: more(server), page: server.page, action: Action("Kill") { [self] in kill(server) },
                isBusy: killing.contains(server.id))
        }
        return Ranking(title: "Open ports", length: entries.count, entries: entries)
    }

    private func more(_ server: Server) -> Ranking.Entry.More? {
        let hidden = server.ports.count - server.shownPorts.count
        return hidden == 0 ? nil : .init(mark: "+\(hidden)", text: "All its ports\n\n\(Server.text(server.ports))")
    }

    func panelDidOpen() {
        refreshing?.cancel()
        refreshing = Task { [weak self] in
            while !Task.isCancelled {
                await self?.sample()
                try? await Task.sleep(for: Self.interval)
            }
        }
    }

    func panelDidClose() {
        refreshing?.cancel()
        refreshing = nil
    }

    private func kill(_ server: Server) {
        killing.insert(server.id)
        server.kill()
        Task { [weak self] in
            try? await Task.sleep(for: Self.killWait)
            self?.killing.remove(server.id)
        }
    }

    private func sample() async {
        let found = await Task.detached(priority: .utility) { Server.sample() }.value
        guard !Task.isCancelled else { return }
        servers = found
        killing.formIntersection(found.map(\.id))
    }
}
