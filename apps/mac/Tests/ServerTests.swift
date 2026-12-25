import Testing

@testable import Activity

/// Killing the wrong process would take down something the user never clicked.
struct ServerTests {
    private func listener(
        _ pid: Int32, parent: Int32 = 1, ports: Set<UInt16>, tool: String = "next", folder: String? = nil
    ) -> Server.Listener {
        .init(pid: pid, parent: parent, started: 1, tool: tool, place: folder.flatMap(place), ports: ports)
    }

    /// Only "shop" has a repository.
    private func place(_ folder: String) -> Place? {
        Place(folder, home: "/Users/me") { $0 == "/Users/me/code/shop" }
    }

    @Test(arguments: [
        "/opt/homebrew/Cellar/node/24/bin/node", "/Users/me/shop/node_modules/workerd/bin/workerd",
        "/opt/homebrew/Frameworks/Python.framework/Versions/3.13/Resources/Python.app/Contents/MacOS/Python",
        "/Applications/Xcode.app/Contents/Developer/Library/Python.app/Contents/MacOS/Python",
    ])
    func listsWhatTheUserStarted(path: String) {
        #expect(Server.isStartedByUser(path, folder: "/Users/me/shop"))
    }

    @Test func helpersAppsDownloadedAreLeftOut() {
        let node = "/Users/me/Library/Application Support/tool/bin/node"
        #expect(!Server.isStartedByUser(node, folder: "/"))
        #expect(!Server.isStartedByUser(node, folder: nil))
        #expect(Server.isStartedByUser(node, folder: "/Users/me/shop"))
    }

    @Test(arguments: [
        "/usr/libexec/rapportd", "/System/Library/CoreServices/ControlCenter.app/Contents/MacOS/ControlCenter",
        "/Applications/Notes.app/Contents/Resources/node",
        "/Applications/Editor.app/Contents/Resources/Python.app/Contents/MacOS/Python",
        "/Applications/Xcode.app/Contents/Developer/Applications/Simulator.app/Contents/MacOS/Simulator",
        "/Library/Developer/CoreSimulator/Volumes/iOS/usr/libexec/sharingd",
    ])
    func leavesAppsAndMacOSOut(path: String) {
        #expect(!Server.isStartedByUser(path, folder: "/Users/me/shop"))
    }

    @Test func workersShareTheirServersRow() {
        let servers = Server.grouped([
            listener(12, parent: 11, ports: [9229]), listener(11, parent: 10, ports: [4242]),
            listener(13, parent: 12, ports: [4242]),
        ])
        #expect(servers.map { $0.listeners.map(\.pid) } == [[11, 12, 13]])
        #expect(servers.first?.ports == [4242, 9229])
    }

    @Test func unrelatedServersInOneFolderStayApart() {
        let servers = Server.grouped([listener(20, ports: [5173]), listener(21, ports: [3000])])
        #expect(servers.map(\.ports) == [[3000], [5173]])
    }

    @Test func theRowShowsPortsTheUserPicked() {
        func shown(_ ports: Set<UInt16>) -> [UInt16] { Server(listeners: [listener(1, ports: ports)]).shownPorts }
        #expect(shown([57320, 9229, 4242, 57325]) == [4242, 9229])
        #expect(shown([3002, 3001, 3000]) == [3000, 3001])
        #expect(shown([57320]) == [57320])
    }

    @Test func onlyProjectsHaveAPageToPeekAt() {
        func page(_ ports: Set<UInt16>, folder: String? = "/Users/me/code/shop") -> String? {
            Server(listeners: [listener(1, ports: ports, folder: folder)]).page?.absoluteString
        }
        #expect(page([57320, 9229, 4242]) == "http://localhost:4242")
        #expect(page([9229, 9999]) == "http://localhost:9999")
        #expect(page([9229]) == nil)
        #expect(page([5432], folder: "/opt/homebrew/var/postgres") == nil)
        #expect(page([5432], folder: nil) == nil)
    }

    @Test func rowsGoByProjectThenTool() {
        func row(_ folder: String?, tool: String = "next") -> [String?] {
            let server = Server(listeners: [listener(1, ports: [1], tool: tool, folder: folder)])
            return [server.title, server.detail]
        }
        #expect(row("/Users/me/code/shop/apps/web") == ["shop", "next · apps/web"])
        #expect(row("/Users/me/code/shop") == ["shop", "next"])
        #expect(row("/Users/me/notes") == ["notes", "next"])
        #expect(row("/opt/homebrew/var/postgres", tool: "postgres") == ["postgres", nil])
        #expect(row("/Users/me/Library/redis", tool: "redis-server") == ["redis-server", nil])
        #expect(row("/", tool: "caddy") == ["caddy", nil])
        #expect(row(nil, tool: "caddy") == ["caddy", nil])
    }

    @Test func foldersMacOSGuardsAreNeverLookedInto() {
        let place = Place("/Users/me/Documents/shop/web", home: "/Users/me") { _ in
            Issue.record("Looked inside")
            return true
        }
        #expect(place?.project == "web")
    }

    @Test(
        arguments: [
            (["/Users/me/shop/node_modules/.bin/next", "dev"], "next"),
            (["--no-warnings", "/shop/node_modules/wrangler/wrangler-dist/cli.js", "dev"], "wrangler"),
            (["/shop/node_modules/.pnpm/vite@7/node_modules/vite/bin/vite.js"], "vite"),
            (["/shop/node_modules/@nestjs/cli/bin/nest.js"], "@nestjs/cli"),
            (["--require", "/shop/setup.js", "server.js"], "server.js"),
            (["-m", "http.server", "8000"], "http.server"), (["/shop/.venv/bin/uvicorn", "app:main"], "uvicorn"),
            (["run", "dev"], nil), ([], nil),
        ] as [([String], String?)])
    func namesWhatARunnerRuns(arguments: [String], tool: String?) {
        #expect(Tool.name(in: arguments) == tool)
    }
}
