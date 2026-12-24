import ConsoleKit
import Foundation

/// What a server shows in a browser: its address, and what answers there.
struct Page: Sendable {
    let url: URL
    let port: Int
    private let owner: Running

    /// Ports Node opens for a debugger, with nothing to see.
    private static let debugging: Set<Int> = [9229, 9230]

    /// A server's own page comes before those of what it started, such as the API behind a site. It's at "localhost",
    /// where its sign-ins are kept and what it expects to be called, unless something else has the same port there:
    /// then at its own address, so it's never the other's page.
    init?(of server: Running, and started: [Running] = [], in family: Family, launch: (Running) -> Launch) {
        let whole = [server] + started
        let every = whole.reduce(into: Set<Int>()) { $0.formUnion($1.ports) }.subtracting(Self.debugging)
        guard
            let port = Server.shown(server.ports.subtracting(Self.debugging), hidesTemporary: true).first
                ?? Server.shown(every).first,
            let owner = whole.first(where: { $0.ports.contains(port) })
        else { return nil }
        let members = Set(whole.map(\.pid))
        func addresses(_ processes: some Sequence<Running>) -> Set<String> {
            processes.reduce(into: []) { $0.formUnion($1.addresses[port] ?? []) }
        }
        let others = addresses(family.members.values.filter { !members.contains($0.pid) })
        // Only what led to it: another part of the project can be secure by itself.
        let line = [owner] + family.ancestors(of: owner.pid).filter { members.contains($0.pid) }
        let isSecure = line.contains { launch($0).arguments.contains(where: Self.asksForSecure) }
        guard let host = Self.host(addresses(whole), others: others),
            let url = URL(string: "\(isSecure ? "https" : "http")://\(host.contains(":") ? "[\(host)]" : host):\(port)")
        else { return nil }
        self.url = url
        self.port = port
        self.owner = owner
    }

    /// The same process still has the port. Another project's server can have it by now.
    var isOpen: Bool {
        Running(owner.pid).map { $0.started == owner.started && $0.ports.contains(port) } ?? false
    }

    private static func asksForSecure(_ argument: String) -> Bool {
        ["--https", "--https=true", "--experimental-https"].contains(argument)
    }

    /// What to call the Mac to reach something at `own` and not at `others`; nil when there's no way to. An exact
    /// address wins over all of them ("0.0.0.0" and "::"), and "0.0.0.0" over "::".
    static func host(_ own: Set<String>, others: Set<String>) -> String? {
        let local: Set<String> = ["127.0.0.1", "::1", "0.0.0.0", "::"]
        if !own.isEmpty, own.isDisjoint(with: local) { return own.sorted()[0] }
        if own.isEmpty || others.isDisjoint(with: local) { return "localhost" }
        func takes(_ order: [String]) -> Bool {
            order.first { own.contains($0) || others.contains($0) }.map(own.contains) ?? false
        }
        return takes(["127.0.0.1", "0.0.0.0", "::"]) ? "127.0.0.1" : takes(["::1", "::"]) ? "::1" : nil
    }
}
