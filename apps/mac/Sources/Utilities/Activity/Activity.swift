import AppKit
import ConsoleKit
import Observation

/// What the Mac is busy with: memory and CPU at a glance, which apps hold the most memory, and what runs on open
/// ports. It reads only while the panel is open.
@MainActor
@Observable
public final class Activity: Utility {
    public let name = "Activity"
    public let icon = Icon.analytics
    private let ports = Ports()
    private var memoryUsed = System.memoryUsed()
    /// Nil until two readings after the panel opens, so the first number isn't an average since it last closed.
    private var load: Double?
    private var apps: [AppMemory.Group] = []
    @ObservationIgnored private var ticks = System.Ticks.now()
    @ObservationIgnored private var refresh: Task<Void, Never>?
    @ObservationIgnored private var icons: [String: NSImage] = [:]
    @ObservationIgnored private var identifiers: [String: String] = [:]
    @ObservationIgnored private var names: [String: String] = [:]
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
        let memory = Bytes.fraction(memoryUsed, of: System.memoryTotal, unit: .memory)
        return [
            Meter(
                icon: .chip, title: "Memory", value: "\(memory) used", short: memory,
                share: Double(memoryUsed) / Double(System.memoryTotal)),
            Meter(
                icon: .processor, title: "CPU", value: load.map { "\(Int(($0 * 100).rounded()))%" } ?? "…", share: load),
        ]
    }

    public var rankings: [Ranking] {
        [
            Ranking(
                title: "Memory by app", length: Self.topApps,
                entries: apps.prefix(Self.topApps).map { app in
                    Ranking.Entry(
                        id: app.id, glyph: .app(icon(for: app.path)), title: name(for: app.path),
                        value: Bytes.text(app.bytes, unit: .memory),
                        action: quittable.contains(app.id)
                            ? Action(Self.isSimulator(app) ? "Shut down" : "Quit") { [self] in quit(app) } : nil,
                        isBusy: quitting.contains(app.id))
                }),
            ports.ranking,
        ].compactMap(\.self)
    }

    public func panelDidOpen() {
        ports.panelDidOpen()
        // An app can take a new name with an update.
        names = [:]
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
        ports.panelDidClose()
        refresh?.cancel()
        refresh = nil
    }

    private func quit(_ app: AppMemory.Group) {
        quitting.insert(app.id)
        app.copies.forEach(Quit.app)
        Task { [weak self] in
            try? await Task.sleep(for: Self.quitWait)
            self?.quitting.remove(app.id)
        }
    }

    private static func isSimulator(_ app: AppMemory.Group) -> Bool { app.path == AppMemory.simulators }

    private func sample() async {
        let earlier = ticks
        let reading = await Task.detached(priority: .utility) {
            (
                memory: System.memoryUsed(), ticks: System.Ticks.now(), apps: AppMemory.sample(),
                inDock: Quit.appsInDock
            )
        }.value
        guard !Task.isCancelled else { return }
        memoryUsed = reading.memory
        load = reading.ticks.load(since: earlier)
        ticks = reading.ticks
        // Parts of macOS are left out: there's nothing the user can do about them.
        let inDock = reading.inDock
        apps = AppMemory.grouped(
            reading.apps.filter { !Quit.isPartOfMacOS($0.path, inDock: inDock) }, id: identifier)
        quittable = Set(
            apps.prefix(Self.topApps).filter { $0.copies.allSatisfy { Quit.canQuit($0, inDock: inDock) } }.map(\.id))
        quitting.formIntersection(apps.map(\.id))
    }

    /// What makes two copies the same app: the bundle identifier, or the path for anything without one.
    private func identifier(for path: String) -> String {
        if let identifier = identifiers[path] { return identifier }
        let identifier = Bundle(path: path)?.bundleIdentifier ?? path
        identifiers[path] = identifier
        return identifier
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

    private func name(for path: String) -> String {
        if let name = names[path] { return name }
        let name = Self.displayName(path)
        names[path] = name
        return name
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
