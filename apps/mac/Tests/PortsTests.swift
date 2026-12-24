import ConsoleKit
import Foundation
import Testing

@testable import Activity

/// Which open ports are a dev server's to stop, and which are only shown. Every process here is made up.
struct PortsTests {
    private static let now = Date(timeIntervalSince1970: 1_000_000)

    private static let plain = Launch(arguments: ["node", "server.js"])

    private func process(
        _ pid: pid_t, parent: pid_t = 1, path: String = "/opt/bin/node", ports: Set<Int> = [],
        connected: Set<Int> = [], addresses: [Int: Set<String>] = [:], hoursAgo: Double = 5
    ) -> Running {
        Running(
            pid: pid, parent: parent, started: Self.now - hoursAgo * 3600, path: path, ports: ports,
            connections: Set(connected.map { .init(port: $0, other: 60000) }), addresses: addresses)
    }

    private func find(
        _ processes: [Running], services: Set<pid_t> = [], peeks: Set<Int> = [], launches: [pid_t: Launch] = [:],
        folders: [pid_t: String] = [:], isFree: Bool = true
    ) -> Server.Found {
        Server.find(
            in: Family(processes), services: services, peeks: peeks,
            asking: .init(
                folder: { Workplace(folder: folders[$0.pid] ?? "/me/shop", home: "/me", exists: { _ in false }) },
                home: { folders[$0.pid] }, launch: { launches[$0.pid] ?? Self.plain }, bytes: { _ in 100 },
                isFree: { _ in isFree }))
    }

    @Test func aServerCountsWhatItStarted() {
        let found = find([
            process(10, ports: [3000, 60001]), process(11, parent: 10, ports: [60002]), process(12, parent: 11),
        ])
        #expect(found.servers.map(\.ports) == [[3000]])
        #expect(found.servers[0].bytes == 300)
        #expect(found.servers[0].isUnused(at: Self.now))
        #expect(found.holders.isEmpty)
    }

    @Test func anOpenTabMeansInUse() {
        let found = find([process(10, ports: [3000]), process(11, parent: 10, connected: [3000])])
        #expect(!found.servers[0].isUnused(at: Self.now))
        #expect(Ports.detail(found.servers[0], at: Self.now) == "Port 3000, in use")
        // Its own connections to somewhere else don't count.
        #expect(find([process(10, ports: [3000], connected: [51000])]).servers[0].isUnused(at: Self.now))
    }

    @Test func aNewServerGetsTimeToBeOpened() {
        let server = find([process(10, ports: [3000], hoursAgo: 0.5)]).servers[0]
        #expect(!server.isUnused(at: Self.now))
        #expect(Ports.detail(server, at: Self.now) == "Port 3000, open 30 min")
    }

    @Test func aClosedSessionLeavesItsServersBehind() {
        let launch = Launch(arguments: ["node", "server.js"], agent: ["CLAUDECODE": "1", "CLAUDE_PID": "50"])
        let closed = find([process(10, ports: [3000], hoursAgo: 0.1)], launches: [10: launch]).servers[0]
        #expect(closed.agent == .init(name: "Claude Code", isOpen: false))
        #expect(closed.isUnused(at: Self.now))
        #expect(Ports.detail(closed, at: Self.now) == "Port 3000, left by Claude Code")

        let session = process(50, path: "/me/.local/share/claude/versions/2.1/claude", hoursAgo: 9)
        let open = find([process(10, ports: [3000]), session], launches: [10: launch]).servers[0]
        #expect(open.agent?.isOpen == true)
        // Another program was given the session's number since.
        let reused = find([process(10, ports: [3000]), process(50, hoursAgo: 1)], launches: [10: launch]).servers[0]
        #expect(reused.agent?.isOpen == false)
        // Installed with npm, the session runs as Node.
        let npm = find(
            [process(10, ports: [3000]), process(50, hoursAgo: 9)],
            launches: [10: launch, 50: Launch(arguments: ["claude"])]
        ).servers[0]
        #expect(npm.agent?.isOpen == true)
        // Not seeing the session isn't the same as knowing it closed.
        let unseen = find([process(10, ports: [3000], hoursAgo: 0.1)], launches: [10: launch], isFree: false).servers[0]
        #expect(unseen.agent?.isOpen == nil)
        #expect(!unseen.isUnused(at: Self.now))
    }

    @Test func aPageThatAsksNowAndThenIsStillInUse() {
        var server = find([process(10, ports: [3000])]).servers[0]
        server.lastUsed = Self.now - 60
        #expect(!server.isUnused(at: Self.now))
        #expect(Ports.detail(server, at: Self.now) == "Port 3000, open 5 hr")
        server.lastUsed = Self.now - 2 * 3600
        #expect(server.isUnused(at: Self.now))
    }

    @Test func connectionsThatCannotBeReadAreNotCalledUnused() {
        var child = process(11, parent: 10)
        child.isReadable = false
        let server = find([process(10, ports: [3000]), child]).servers[0]
        #expect(server.isConnected == nil)
        #expect(!server.isUnused(at: Self.now))
    }

    /// Servers that write over their own settings still have the agent's mark around them.
    @Test func theMarkIsFoundOnWhatIsAroundAServer() {
        let mark = Launch(agent: ["CLAUDE_PID": "50"])
        #expect(
            find([process(9), process(10, parent: 9, ports: [3000])], launches: [9: mark]).servers[0].agent != nil)
        #expect(
            find([process(10, ports: [3000]), process(11, parent: 10)], launches: [11: mark]).servers[0].agent != nil)
    }

    /// Its own agent's mark is about that agent, not about who started the server.
    @Test func anAgentAServerStartedDidNotStartIt() {
        let found = find(
            [process(10, ports: [3000]), process(11, parent: 10), process(12, parent: 11)],
            launches: [11: Launch(arguments: ["claude"]), 12: Launch(agent: ["CLAUDE_PID": "11"])])
        #expect(found.servers[0].agent == nil)
    }

    /// A tunnel or a database, started from a project's folder, isn't the project's server.
    @Test func onlyWhatRunsAProjectsCodeIsAServer() {
        let found = find(
            [
                process(10, path: "/usr/bin/ssh", ports: [8080]),
                process(11, path: "/opt/bin/postgres", ports: [5433]),
                process(12, path: "/me/shop/target/debug/shop", ports: [8000]), process(13, ports: [8001]),
            ], launches: [13: Launch()])
        #expect(found.servers.map(\.ports) == [[8000]])
    }

    /// Stopping one of these would end someone's session, or do nothing.
    @Test func neverOffersToStopWhatIsNotAServer() {
        let found = find(
            [
                process(10, path: "/Applications/Design.app/Contents/MacOS/Design", ports: [3845]),
                process(11, path: "/me/.local/share/claude/versions/2.1/claude", ports: [4001]),
                process(12, ports: [4002]), process(13, path: "/usr/libexec/rapportd", ports: [4003]),
                process(14, ports: [5432]), process(15), process(16, parent: 15, ports: [4004]),
                process(17, ports: [37777]),
            ], services: [14, 15],
            launches: [
                12: Launch(arguments: ["node", "--no-warnings", "/opt/lib/node_modules/@openai/codex/bin/codex.js"])
            ],
            folders: [17: "/me/.memory"])
        #expect(found.servers.isEmpty)
        #expect(found.holders.count == 6)  // Two serve the same project.
        #expect(found.holders.contains { $0.source == .service("memory") })
    }

    @Test func aServerOpensItsOwnPage() {
        func page(_ processes: [Running], _ launches: [pid_t: Launch] = [:]) -> String? {
            find(processes, launches: launches).servers.first?.page?.url.absoluteString
        }
        // The API it started comes second, whatever its number.
        #expect(
            page([process(10, ports: [5174, 5173]), process(11, parent: 10, ports: [3000])]) == "http://localhost:5173")
        // One that only starts another shows that one's.
        #expect(
            page([process(10, ports: [60001]), process(11, parent: 10, ports: [3011])]) == "http://localhost:3011")
        // A debugger's port has nothing to see.
        #expect(page([process(10, ports: [9229, 9500])]) == "http://localhost:9500")
        #expect(page([process(10, ports: [9229])]) == nil)
        let secure = Launch(arguments: ["node", "next", "dev", "--experimental-https"])
        #expect(page([process(10, ports: [3000])], [10: secure]) == "https://localhost:3000")
        #expect(
            page([process(10, ports: [3000]), process(11, parent: 10, ports: [4000])], [11: secure])
                == "http://localhost:3000")
    }

    @Test func twoServersOnOnePortOpenTheirOwnPages() {
        let found = find(
            [
                process(10, ports: [3000], addresses: [3000: ["127.0.0.1"]]),
                process(20, ports: [3000], addresses: [3000: ["::1"]]),
            ], folders: [10: "/me/shop", 20: "/me/blog"])
        let pages = Dictionary(
            uniqueKeysWithValues: found.servers.map { ($0.project.name, $0.page?.url.absoluteString) })
        #expect(pages == ["shop": "http://127.0.0.1:3000", "blog": "http://[::1]:3000"])
    }

    @Test func thePageIsWhereTheServerAnswers() {
        #expect(Page.host(["127.0.0.1"], others: []) == "localhost")
        #expect(Page.host(["::"], others: []) == "localhost")
        // The same port on the Mac's other addresses, such as a tunnel's, isn't in the way.
        #expect(Page.host(["127.0.0.1"], others: ["100.64.0.1"]) == "localhost")
        #expect(Page.host(["::"], others: ["127.0.0.1"]) == "::1")
        #expect(Page.host(["::"], others: ["::1"]) == "127.0.0.1")
        #expect(Page.host(["0.0.0.0"], others: ["::1"]) == "127.0.0.1")
        #expect(Page.host(["::"], others: ["0.0.0.0"]) == "::1")
        // Taken on every side, there's no page to offer.
        #expect(Page.host(["::"], others: ["127.0.0.1", "::1"]) == nil)
        #expect(Page.host(["192.168.1.4"], others: []) == "192.168.1.4")
    }

    @Test func aServiceOpensOnlyWhenItCouldBeAPage() {
        let found = find(
            [
                process(10, ports: [4848]), process(20, path: "/opt/bin/postgres", ports: [5432]),
            ], services: [10, 20], folders: [10: "/me/shop", 20: "/me/data"])
        #expect(found.servers.isEmpty)
        #expect(found.holders.map(\.page?.url.absoluteString) == ["http://localhost:4848", nil])
    }

    @Test func aPageIsGoneOnceItsPortIs() throws {
        // This process, but with a port it doesn't have.
        let me = try #require(Running(getpid()))
        let was = Running(pid: me.pid, parent: me.parent, started: me.started, path: me.path, ports: [1])
        let page = try #require(Page(of: was, in: Family([was])) { _ in Self.plain })
        #expect(!page.isOpen)
    }

    @Test func readsTheAddressAPortIsOpenOn() throws {
        let socket = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(socket) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var size = socklen_t(MemoryLayout<sockaddr_in>.size)
        let port =
            withUnsafeMutablePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    bind(socket, $0, size) == 0 && listen(socket, 1) == 0 && getsockname(socket, $0, &size) == 0
                }
            } ? Int(UInt16(bigEndian: address.sin_port)) : 0
        #expect(port > 0)
        #expect(try #require(Running(getpid())).addresses[port] == ["127.0.0.1"])
    }

    @Test func aProjectAnotherOneStartedIsItsOwn() {
        let found = find(
            [
                process(10, ports: [3000]), process(20, parent: 10, ports: [4000]),
                process(21, parent: 20, ports: [4001]),
            ], folders: [10: "/me/shop", 20: "/me/blog", 21: "/me/blog"])
        #expect(Set(found.servers.map(\.ports)) == [[3000], [4000, 4001]])
    }

    @Test func everyPortIsListedSomewhere() {
        let server = find([process(10, ports: [3000, 3001, 3002])]).servers[0]
        #expect(Ports.detail(server, at: Self.now) == "Ports 3000 & 2 more, unused")
        #expect(Ports.info(server, at: Self.now).hasSuffix("Ports 3000, 3001, 3002"))
    }

    @Test func lookingAtAPageIsNotUsingIt() {
        let server = Running(
            pid: 10, parent: 1, started: Self.now - 5 * 3600, path: "/opt/bin/node", ports: [3000],
            connections: [.init(port: 3000, other: 51000)])
        #expect(find([server]).servers[0].isConnected == true)
        #expect(find([server], peeks: [51000]).servers[0].isUnused(at: Self.now))
        // Someone else's tab counts, whoever else is looking.
        var shared = server
        shared.connections.insert(.init(port: 3000, other: 52000))
        #expect(find([shared], peeks: [51000]).servers[0].isConnected == true)
    }

    @Test func hidesPortsNobodyPicked() {
        #expect(Server.shown([60001, 3000, 60002]) == [3000])
        #expect(Server.shown([60001]) == [60001])
        #expect(Server.shown([60001], hidesTemporary: true).isEmpty)
    }

    /// Beside two buttons there's room for about 30 letters.
    @Test func detailsFitBesideTheButtons() {
        let left = Launch(arguments: ["node", "server.js"], agent: ["CLAUDECODE": "1", "CLAUDE_PID": "50"])
        let details = [[3210], [3210, 3211], [3210, 3211, 3212, 8787]].flatMap { ports in
            [[:], [10: left]].map { (launches: [pid_t: Launch]) in
                let server = find([process(10, ports: Set(ports), hoursAgo: 14)], launches: launches).servers[0]
                return Ports.detail(server, at: Self.now)
            }
        }
        #expect(
            details == [
                "Port 3210, unused, open 14 hr", "Port 3210, left by Claude Code", "Ports 3210 & 3211, unused",
                "Ports 3210 & 3211, left open", "Ports 3210 & 3 more, unused", "Ports 3210 & 3 more, left open",
            ])
    }

    @Test func portsAndAgesReadShort() {
        #expect(Ports.text([3000]) == "Port 3000")
        #expect(Ports.text([3210, 3211]) == "Ports 3210 & 3211")
        #expect(Ports.text([1, 2, 3, 4]) == "Ports 1 & 3 more")
        let ages = [0.001, 0.5, 1.5, 47, 72].map { Ports.age(Self.now - $0 * 3600, at: Self.now) }
        #expect(ages == ["1 min", "30 min", "1 hr", "47 hr", "3 days"])
    }

    @Test func appsAreNotServices() {
        let list = "PID\tStatus\tLabel\n1862\t0\thomebrew.db\n-\t0\tcom.idle\n99\t0\tapplication.com.design.1\n"
        #expect(Ports.parse(list) == [1862])
    }

    @Test func toolsAreReadFromTheirArguments() {
        #expect(Server.tool(["node", "node_modules/vite/bin/vite.js", "--port", "1"], path: "/n/node") == "Vite")
        #expect(Server.tool(["node", "/a/.bin/next", "dev"], path: "/n/node") == "Next.js")
        #expect(Server.tool(["next-server (v16.3.6)"], path: "/n/node") == "Next.js")
        #expect(Server.tool(["Python", "-m", "http.server"], path: "/n/Python") == "Python file server")
        #expect(Server.tool(["python3", "server.py"], path: "/n/python3.12") == "Python")
    }

    /// The rest of the environment can hold passwords and keys.
    @Test func keepsNothingElseOfTheEnvironment() {
        var bytes = withUnsafeBytes(of: Int32(2)) { Array($0) }
        bytes += Array("/bin/node\0\0\0node\0/x/chroma.js\0SECRET=1\0CLAUDE_PID=50\0PATH=/bin\0".utf8)
        let launch = Launch(bytes[...])
        #expect(launch.arguments == ["node", "/x/chroma.js"])
        #expect(launch.agent == ["CLAUDE_PID": "50"])
        #expect(launch.script == "chroma")
        #expect(Launch([1, 2]).arguments.isEmpty)
    }
}
