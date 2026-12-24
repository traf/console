import ConsoleKit
import Darwin
import Foundation

/// One of the user's processes, with what it takes to tell a dev server from the rest: its parent, when it started
/// and the ports it has open.
struct Running: Sendable {
    let pid: pid_t
    let parent: pid_t
    /// With the number, what makes it this process and not a later one that was given the same number.
    let started: Date
    let path: String
    /// Ports it listens on.
    var ports: Set<Int> = []
    /// The addresses it listens on, by port: "127.0.0.1", "::1", or "0.0.0.0" and "::" for all of them.
    var addresses: [Int: Set<String>] = [:]
    /// The connections open now.
    var connections: Set<Connection> = []
    /// macOS let its connections be read. Without them there's no telling whether it's in use.
    var isReadable = true

    /// Its own end, and the other one's.
    struct Connection: Hashable, Sendable {
        let port: Int
        let other: Int
    }

    /// Console's own ends of what its peek at a page has open. Looking at a server isn't using it.
    static func peeks(in processes: [Running]) -> Set<Int> {
        let me = getpid()
        let own = processes.filter {
            $0.path.hasSuffix("/com.apple.WebKit.Networking") && Processes.responsible(for: $0.pid) == me
        }
        // Asked again, for what opened while the rest was being read.
        return Set((own + own.compactMap { Running($0.pid) }).flatMap(\.connections).map(\.port))
    }

    static func all() -> [Running] { Processes.all().compactMap { Running($0) } }

    init(
        pid: pid_t, parent: pid_t, started: Date, path: String, ports: Set<Int> = [], connections: Set<Connection> = [],
        addresses: [Int: Set<String>] = [:]
    ) {
        self.pid = pid
        self.parent = parent
        self.started = started
        self.path = path
        self.ports = ports
        self.connections = connections
        self.addresses = addresses
    }

    /// Nil for other users' processes and ones that just ended.
    init?(_ pid: pid_t) {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size, info.pbi_uid == getuid(),
            let path = Processes.executable(of: pid)
        else { return nil }
        self.pid = pid
        parent = pid_t(info.pbi_ppid)
        started = Date(
            timeIntervalSince1970: Double(info.pbi_start_tvsec) + Double(info.pbi_start_tvusec) / 1_000_000)
        self.path = path
        readSockets()
    }

    private mutating func readSockets() {
        let stride = MemoryLayout<proc_fdinfo>.stride
        var files: [proc_fdinfo] = []
        var read = 0
        // It can open more files between asking how many there are and reading them, so a full list is read again.
        repeat {
            let room = max(Int(proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)) / stride, files.count) + 32
            files = [proc_fdinfo](repeating: proc_fdinfo(), count: room)
            read = Int(proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &files, Int32(room * stride))) / stride
        } while read == files.count
        isReadable = read > 0
        for file in files.prefix(max(read, 0)) where file.proc_fdtype == PROX_FDTYPE_SOCKET {
            var socket = socket_fdinfo()
            let size = Int32(MemoryLayout<socket_fdinfo>.size)
            guard proc_pidfdinfo(pid, file.proc_fd, PROC_PIDFDSOCKETINFO, &socket, size) == size,
                socket.psi.soi_kind == SOCKINFO_TCP
            else { continue }
            let tcp = socket.psi.soi_proto.pri_tcp
            let port = Int(UInt16(bigEndian: UInt16(truncatingIfNeeded: tcp.tcpsi_ini.insi_lport)))
            switch tcp.tcpsi_state {
            case Int32(TSI_S_LISTEN):
                ports.insert(port)
                if let address = Self.address(tcp.tcpsi_ini) { addresses[port, default: []].insert(address) }
            case Int32(TSI_S_ESTABLISHED):
                let other = Int(UInt16(bigEndian: UInt16(truncatingIfNeeded: tcp.tcpsi_ini.insi_fport)))
                connections.insert(Connection(port: port, other: other))
            default: break
            }
        }
    }

    private static func address(_ socket: in_sockinfo) -> String? {
        var local = socket.insi_laddr
        var text = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
        let isShort = Int32(socket.insi_vflag) & INI_IPV6 == 0
        let isRead = withUnsafePointer(to: &local) { local in
            isShort
                ? withUnsafePointer(to: local.pointee.ina_46.i46a_addr4) {
                    inet_ntop(AF_INET, $0, &text, socklen_t(text.count)) != nil
                } : inet_ntop(AF_INET6, local, &text, socklen_t(text.count)) != nil
        }
        return isRead ? String(cString: text) : nil
    }

    /// Still the same process, not a later one with its number.
    var isStillRunning: Bool { Running(pid).map { $0.started == started && $0.path == path } ?? false }

    /// Certain to have ended: its number is free, was given to something else, or only waits for its parent to notice.
    /// Not being able to read it says nothing.
    var hasEnded: Bool {
        if let now = Running(pid) { return now.started != started }
        if Self.isFree(pid) { return true }
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        // Asked with a 1, it also finds ones that ended.
        return proc_pidinfo(pid, PROC_PIDTBSDINFO, 1, &info, size) == size && info.pbi_status == UInt32(SZOMB)
    }

    static func isFree(_ pid: pid_t) -> Bool { kill(pid, 0) == -1 && errno == ESRCH }

    var launch: Launch { Launch(pid) }
}

/// Who started what, to go from a process to what it runs, or to what runs it.
struct Family: Sendable {
    let members: [pid_t: Running]
    private let children: [pid_t: [pid_t]]

    init(_ processes: [Running]) {
        members = Dictionary(processes.map { ($0.pid, $0) }) { $1 }
        children = Dictionary(grouping: processes, by: \.parent).mapValues { $0.map(\.pid) }
    }

    /// Everything it started, and what that started, without itself.
    func descendants(of pid: pid_t) -> [Running] {
        var found: [Running] = []
        var seen: Set<pid_t> = [pid]
        var next = children[pid] ?? []
        while let pid = next.popLast() {
            guard seen.insert(pid).inserted, let member = members[pid] else { continue }
            found.append(member)
            next += children[pid] ?? []
        }
        return found
    }

    /// What started it, nearest first.
    func ancestors(of pid: pid_t) -> [Running] {
        var found: [Running] = []
        var seen: Set<pid_t> = [pid]
        var parent = members[pid]?.parent
        while let pid = parent, seen.insert(pid).inserted, let member = members[pid] {
            found.append(member)
            parent = member.parent
        }
        return found
    }
}
