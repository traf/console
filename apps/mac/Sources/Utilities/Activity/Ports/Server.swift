import ConsoleKit
import Darwin
import Foundation

/// Something the user started that holds ports open, such as a dev server or a database, with the processes it
/// opened them through. Apps and parts of macOS hold ports too, but those aren't the user's to kill from here.
struct Server: Identifiable, Sendable {
    /// One process listening for connections.
    struct Listener: Sendable, Equatable {
        let pid: pid_t
        let parent: pid_t
        /// When it started, in microseconds. A number is reused once its process ends, so both say which one it is.
        let started: UInt64
        let tool: String
        let place: Place?
        let ports: Set<UInt16>
    }

    /// The one that started the rest comes first.
    let listeners: [Listener]
    var id: String { "server-\(listeners[0].pid)-\(listeners[0].started)" }
    /// The project, since every other server is a node. Ones outside a project go by what they are.
    var title: String { listeners[0].place?.project ?? listeners[0].tool }
    var detail: String? {
        listeners[0].place.map { [listeners[0].tool, $0.inside].compactMap(\.self).joined(separator: " · ") }
    }
    var ports: [UInt16] { Set(listeners.flatMap(\.ports)).sorted() }

    /// The ports that fit on the row. Those picked by the user come first: tools take any free one, from 49152 up, to
    /// talk to themselves.
    var shownPorts: [UInt16] {
        let picked = ports.filter { $0 < 49152 }
        return Array((picked.isEmpty ? ports : picked).prefix(2))
    }

    /// Ports Node opens for a debugger, with no page to see.
    private static let debugging: Set<UInt16> = [9229, 9230]

    /// What a project shows in the browser. Nil outside one, where databases and the like run.
    var page: URL? {
        guard listeners[0].place != nil else { return nil }
        return (shownPorts + ports).first { !Self.debugging.contains($0) }.flatMap {
            URL(string: "http://localhost:\($0)")
        }
    }

    static func text(_ ports: [UInt16]) -> String { ports.map(String.init).joined(separator: ", ") }

    /// Asks it to end, so it can finish what it's doing. The reading is seconds old, so only processes that are
    /// still the same ones are asked.
    func kill() {
        for listener in listeners where Self.info(of: listener.pid).map(Self.started) == listener.started {
            Darwin.kill(listener.pid, SIGTERM)
        }
    }

    // MARK: Reading

    /// Every server of this user's, lowest port first.
    static func sample() -> [Server] {
        grouped(Processes.all().compactMap(listener))
    }

    /// Joins a process with the ones it started itself, such as a server's workers, as one row. Only direct ones: a
    /// server started from a terminal inside another is its own.
    static func grouped(_ listeners: [Listener]) -> [Server] {
        let pids = Set(listeners.map(\.pid))
        let children = Dictionary(grouping: listeners, by: \.parent)
        func family(_ listener: Listener) -> [Listener] {
            [listener] + (children[listener.pid] ?? []).flatMap(family)
        }
        return listeners.filter { !pids.contains($0.parent) }
            .map { Server(listeners: family($0)) }
            .sorted { ($0.ports.first ?? 0, $0.id) < ($1.ports.first ?? 0, $1.id) }
    }

    /// Whether the user runs this themselves, rather than an app or macOS.
    static func isStartedByUser(_ path: String, folder: String?) -> Bool {
        let system = ["/System/", "/Library/Apple/", "/usr/libexec/", "/usr/sbin/"]
        guard !system.contains(where: path.hasPrefix), !path.contains("/Library/Developer/CoreSimulator/") else {
            return false
        }
        // Helpers that apps download run from there in no folder. Version managers keep node there too, but that runs
        // in a project.
        if path.contains("/Library/Application Support/"), folder == nil || folder == "/" { return false }
        // Xcode's command-line tools live inside its app, and Python comes as a small app of its own.
        let tool = path.range(of: ".app/Contents/Developer/").map { String(path[$0.upperBound...]) } ?? path
        return !tool.split(separator: "/").contains { $0.hasSuffix(".app") && $0 != "Python.app" }
    }

    private static func listener(_ pid: pid_t) -> Listener? {
        guard let path = Processes.executable(of: pid) else { return nil }
        let folder = folder(of: pid)
        guard isStartedByUser(path, folder: folder) else { return nil }
        let ports = ports(of: pid)
        guard !ports.isEmpty, let info = info(of: pid), info.pbi_uid == getuid() else { return nil }
        return Listener(
            pid: pid, parent: pid_t(info.pbi_ppid), started: started(info),
            tool: tool(pid, path: path, parent: pid_t(info.pbi_ppid)), place: folder.flatMap { Place($0) }, ports: ports
        )
    }

    /// Some, like Next, rename themselves and lose what they were started with, so the runner that started them is
    /// asked next.
    private static func tool(_ pid: pid_t, path: String, parent: pid_t) -> String {
        let name = URL(fileURLWithPath: path).lastPathComponent
        guard Tool.isRunner(path) else { return name }
        if let tool = Tool.name(in: Tool.arguments(of: pid)) { return tool }
        guard let starter = Processes.executable(of: parent), Tool.isRunner(starter) else { return name }
        return Tool.name(in: Tool.arguments(of: parent)) ?? name
    }

    private static func info(of pid: pid_t) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        return proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size ? info : nil
    }

    private static func started(_ info: proc_bsdinfo) -> UInt64 {
        info.pbi_start_tvsec * 1_000_000 + info.pbi_start_tvusec
    }

    private static func folder(of pid: pid_t) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let path = withUnsafeBytes(of: info.pvi_cdir.vip_path) {
            String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
        }
        return path.isEmpty ? nil : path
    }

    /// The TCP ports a process is listening on. Its other connections don't count.
    private static func ports(of pid: pid_t) -> Set<UInt16> {
        let stride = MemoryLayout<proc_fdinfo>.stride
        let needed = Int(proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0))
        guard needed > 0 else { return [] }
        var files = [proc_fdinfo](repeating: proc_fdinfo(), count: needed / stride + 16)
        let filled = Int(proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &files, Int32(files.count * stride)))
        var ports: Set<UInt16> = []
        for file in files.prefix(max(filled, 0) / stride) where file.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) {
            var info = socket_fdinfo()
            let size = Int32(MemoryLayout<socket_fdinfo>.size)
            guard proc_pidfdinfo(pid, file.proc_fd, PROC_PIDFDSOCKETINFO, &info, size) == size,
                info.psi.soi_kind == Int32(SOCKINFO_TCP)
            else { continue }
            let tcp = info.psi.soi_proto.pri_tcp
            guard tcp.tcpsi_state == Int32(TSI_S_LISTEN) else { continue }
            ports.insert(UInt16(bigEndian: UInt16(truncatingIfNeeded: tcp.tcpsi_ini.insi_lport)))
        }
        return ports
    }
}
