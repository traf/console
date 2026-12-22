import AppKit
import ConsoleKit
import Observation

/// What the Mac is busy with: memory and CPU at a glance, and which apps hold the most memory. Read-only,
/// and it reads only while the panel is open.
@MainActor
@Observable
public final class Activity: Utility {
    public let name = "Activity"
    public let icon = Icon.analytics
    private var memoryUsed = System.memoryUsed()
    /// Nil until two readings after the panel opens, so the first number isn't an average since it last closed.
    private var load: Double?
    private var apps: [AppMemory.Usage] = []
    @ObservationIgnored private var ticks = System.Ticks.now()
    @ObservationIgnored private var refresh: Task<Void, Never>?
    @ObservationIgnored private var icons: [String: NSImage] = [:]
    /// Apps asked to quit, until they leave the list or the wait runs out.
    private var quitting: Set<String> = []
    /// Which listed apps may be quit, worked out with each reading rather than on every redraw.
    private var quittable: Set<String> = []
    private static let quitWait = Duration.seconds(12)
    private static let interval = Duration.seconds(2)
    private static let firstReading = Duration.milliseconds(500)
    private static let topApps = 5

    public init() {}

    public var meters: [Meter] {
        [
            Meter(
                icon: .chip, title: "Memory", value: Bytes.fraction(memoryUsed, of: System.memoryTotal, unit: .memory)),
            Meter(icon: .processor, title: "CPU", value: load.map { "\(Int(($0 * 100).rounded()))%" } ?? "…"),
        ]
    }

    public var rankings: [Ranking] {
        [
            Ranking(
                title: "Memory by app", length: Self.topApps,
                entries: apps.prefix(Self.topApps).map { app in
                    Ranking.Entry(
                        id: app.path, glyph: .app(icon(for: app.path)), title: Self.displayName(app.path),
                        value: Bytes.text(app.bytes, unit: .memory),
                        action: quittable.contains(app.path)
                            ? Action(Self.isSimulator(app) ? "Shut down" : "Quit") { [self] in quit(app) } : nil,
                        isBusy: quitting.contains(app.path))
                })
        ]
    }

    public func panelDidOpen() {
        refresh?.cancel()
        load = nil
        ticks = System.Ticks.now()
        refresh = Task { [weak self] in
            // A short first wait, so the first CPU number covers a moment, not the time since the panel last closed.
            try? await Task.sleep(for: Self.firstReading)
            while !Task.isCancelled {
                await self?.sample()
                try? await Task.sleep(for: Self.interval)
            }
        }
    }

    public func panelDidClose() {
        refresh?.cancel()
        refresh = nil
    }

    private func quit(_ app: AppMemory.Usage) {
        quitting.insert(app.path)
        Quit.app(app)
        Task { [weak self] in
            try? await Task.sleep(for: Self.quitWait)
            self?.quitting.remove(app.path)
        }
    }

    private static func isSimulator(_ app: AppMemory.Usage) -> Bool { app.path == AppMemory.simulators }

    private func sample() async {
        let earlier = ticks
        let reading = await Task.detached(priority: .utility) {
            (memory: System.memoryUsed(), ticks: System.Ticks.now(), apps: AppMemory.sample())
        }.value
        guard !Task.isCancelled else { return }
        memoryUsed = reading.memory
        load = reading.ticks.load(since: earlier)
        ticks = reading.ticks
        // Parts of macOS are left out: there's nothing the user can do about them.
        let inDock = Quit.appsInDock
        apps = reading.apps.filter { !Quit.isPartOfMacOS($0.path, inDock: inDock) }
        quittable = Set(apps.prefix(Self.topApps).filter { Quit.canQuit($0, inDock: inDock) }.map(\.path))
        quitting.formIntersection(reading.apps.map(\.path))
    }

    /// The app's own icon. Simulators take the icon of the app that hosts them (Simulator, or DeviceHub from
    /// Xcode 27), and bundles without artwork, such as command-line tools, get the executable icon.
    private func icon(for path: String) -> NSImage {
        if let icon = icons[path] { return icon }
        let icon: NSImage
        if path == AppMemory.simulators {
            icon =
                Self.simulatorHost.map { NSWorkspace.shared.icon(forFile: $0.path) }
                ?? NSWorkspace.shared.icon(for: .application)
        } else if Self.hasArtwork(path) {
            icon = NSWorkspace.shared.icon(forFile: path)
        } else {
            icon = NSWorkspace.shared.icon(for: .unixExecutable)
        }
        icons[path] = icon
        return icon
    }

    private static let simulatorHost = ["com.apple.iphonesimulator", "com.apple.dt.Devices"].lazy
        .compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }.first

    private static func hasArtwork(_ path: String) -> Bool {
        let info = Bundle(path: path)?.infoDictionary
        return info?["CFBundleIconFile"] != nil || info?["CFBundleIconName"] != nil
    }

    /// The name the app gives itself, so a bundle on disk called claude.app reads as Claude Code.
    private static func displayName(_ path: String) -> String {
        if path == AppMemory.simulators { return "Simulators" }
        let info = Bundle(path: path)?.localizedInfoDictionary ?? Bundle(path: path)?.infoDictionary
        if let name = (info?["CFBundleDisplayName"] ?? info?["CFBundleName"]) as? String, !name.isEmpty { return name }
        let name = FileManager.default.displayName(atPath: path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }
}
