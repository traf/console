import Darwin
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
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let found = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        var totals: [String: (bytes: UInt64, pids: [pid_t])] = [:]
        for pid in pids.prefix(max(found, 0)) where pid > 0 {
            guard let bytes = footprint(of: pid), let app = simulator(pid) ?? appPath(of: responsible(for: pid)) else {
                continue
            }
            totals[app, default: (0, [])].bytes += bytes
            totals[app, default: (0, [])].pids.append(pid)
        }
        return totals.map { Usage(path: $0.key, bytes: $0.value.bytes, pids: $0.value.pids) }.sorted {
            $0.bytes > $1.bytes
        }
    }

    /// The process's memory footprint, the number Activity Monitor shows as Memory.
    private static func footprint(of pid: pid_t) -> UInt64? {
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        return result == 0 ? info.ri_phys_footprint : nil
    }

    /// The outermost app bundle the process runs from, so a helper inside Chrome.app counts as Chrome.
    private static func appPath(of pid: pid_t) -> String? {
        guard let components = executable(of: pid)?.split(separator: "/", omittingEmptySubsequences: false) else {
            return nil
        }
        guard let end = components.firstIndex(where: { $0.hasSuffix(".app") }) else { return nil }
        return components[...end].joined(separator: "/")
    }

    static func executable(of pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    /// Booted simulators run as many processes from CoreSimulator's own folders, with no app around them and
    /// whether or not a simulator window is open. Count them all under one row, keyed by `simulators`.
    private static func simulator(_ pid: pid_t) -> String? {
        guard let path = executable(of: pid), path.contains("/Library/Developer/CoreSimulator/") else { return nil }
        return simulators
    }

    /// The key of the simulators row. Not a path: there may be no simulator app at all.
    static let simulators = "simulators"

    /// The process macOS holds responsible for `pid`: the app that launched a helper or XPC service. A private
    /// libsystem call that Activity Monitor relies on; without it each process counts only as itself.
    private static func responsible(for pid: pid_t) -> pid_t {
        guard let lookup else { return pid }
        let owner = lookup(pid)
        return owner > 0 ? owner : pid
    }

    private typealias Lookup = @convention(c) (pid_t) -> pid_t
    private static let lookup: Lookup? = dlsym(
        UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid"
    )
    .map { unsafeBitCast($0, to: Lookup.self) }
}
