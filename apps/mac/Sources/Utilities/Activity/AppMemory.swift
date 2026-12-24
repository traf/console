import ConsoleKit
import Foundation

/// Memory per app, the way Activity Monitor attributes it: every process counts toward the app responsible for
/// it, so browser tabs, helpers and web content add up under the app that started them.
enum AppMemory {
    struct Usage: Sendable {
        /// The app bundle's path.
        let path: String
        let bytes: UInt64
        /// Every process counted toward the app, for quitting ones macOS doesn't list as running apps.
        let pids: [pid_t]
    }

    /// Every running copy of one app, such as two versions of a command-line tool, listed as one row.
    struct Group: Sendable {
        let id: String
        /// Largest first.
        let copies: [Usage]
        var path: String { copies[0].path }
        var bytes: UInt64 { copies.reduce(0) { $0 + $1.bytes } }
    }

    /// Joins copies with the same `id`, largest total first.
    static func grouped(_ apps: [Usage], id: (String) -> String) -> [Group] {
        Dictionary(grouping: apps) { id($0.path) }
            .map { Group(id: $0.key, copies: $0.value.sorted { $0.bytes > $1.bytes }) }
            .sorted { $0.bytes > $1.bytes }
    }

    /// Apps by memory, largest first. Processes outside an app (system daemons, other users) are left out.
    static func sample() -> [Usage] {
        var totals: [String: (bytes: UInt64, pids: [pid_t])] = [:]
        for pid in Processes.all() {
            guard let bytes = Processes.memory(of: pid), let app = simulator(pid) ?? app(of: pid) else { continue }
            totals[app, default: (0, [])].bytes += bytes
            totals[app, default: (0, [])].pids.append(pid)
        }
        return totals.map { Usage(path: $0.key, bytes: $0.value.bytes, pids: $0.value.pids) }.sorted {
            $0.bytes > $1.bytes
        }
    }

    private static func app(of pid: pid_t) -> String? {
        Processes.executable(of: Processes.responsible(for: pid)).flatMap(Processes.app)
    }

    /// Booted simulators have no app around them, so they all count under one row, keyed by `simulators`.
    private static func simulator(_ pid: pid_t) -> String? {
        Processes.executable(of: pid).map(Processes.isSimulator) == true ? simulators : nil
    }

    /// The key of the simulators row. Not a path: there may be no simulator app at all.
    static let simulators = "simulators"
}
