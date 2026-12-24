import ConsoleKit
import Darwin
import Foundation

/// What macOS says about what's running now. Each call is cheap and safe off the main thread, and gives nil for what
/// Console isn't allowed to see, such as the memory of another user's process.
enum Processes {
    static func all() -> [pid_t] {
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let found = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        return pids.prefix(max(found, 0)).filter { $0 > 0 }
    }

    static func executable(of pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    /// The process's memory footprint, the number Activity Monitor shows as Memory.
    static func memory(of pid: pid_t) -> UInt64? {
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        return result == 0 ? info.ri_phys_footprint : nil
    }

    /// The folder it's working in, such as the project a dev server was started from.
    static func folder(of pid: pid_t) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let path = withUnsafeBytes(of: &info.pvi_cdir.vip_path) {
            String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
        }
        return path.isEmpty ? nil : path
    }

    /// The outermost app bundle in an executable's path, so a helper inside Chrome.app counts as Chrome.
    static func app(at path: String) -> String? {
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        guard let end = components.firstIndex(where: { $0.hasSuffix(".app") }) else { return nil }
        return components[...end].joined(separator: "/")
    }

    /// Booted simulators run as many processes from CoreSimulator's own folders, with no app around them and
    /// whether or not a simulator window is open.
    static func isSimulator(_ path: String) -> Bool { path.contains("/Library/Developer/CoreSimulator/") }

    /// The process macOS holds responsible for `pid`: the app that launched a helper or XPC service. A private
    /// libsystem call that Activity Monitor relies on; without it each process counts only as itself.
    static func responsible(for pid: pid_t) -> pid_t {
        guard let lookup else { return pid }
        let owner = lookup(pid)
        return owner > 0 ? owner : pid
    }

    private typealias Lookup = @convention(c) (pid_t) -> pid_t
    private static let lookup = PrivateCall.system("responsibility_get_pid_responsible_for_pid", as: Lookup.self)
}
