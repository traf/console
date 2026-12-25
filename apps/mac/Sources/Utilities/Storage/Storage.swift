import ConsoleKit
import Foundation
import Observation

/// What's on the disk: how much is free, and what can be cleared. Files that come back by themselves are cleared
/// from their row; projects and simulators open a list to go through one by one. It measures only when the panel
/// opens, and never clears anything by itself.
@MainActor
@Observable
public final class Storage: Utility {
    public let name = "Storage"
    public let icon = Icon.storage
    private nonisolated static let home = FileManager.default.homeDirectoryForCurrentUser
    /// Less than this isn't worth a click.
    private static let least: UInt64 = 1_000_000

    private var disk: Disk?
    private var junk: [Junk: Junk.Reading] = [:]
    private var projects: [Project]?
    private var simulators: [Simulator]?
    /// What's being cleared, by row.
    private var clearing: [String: Task<Void, Never>] = [:]
    private var error: String?
    private let hasXcode = Junk.xcode.exists(in: home)
    private let hasPackages = Junk.packages.exists(in: home)
    /// Projects take a moment to measure, so opening the panel again soon after keeps the last reading.
    private static let shelfLife = Duration.seconds(300)
    @ObservationIgnored private var projectsMeasured: ContinuousClock.Instant?
    @ObservationIgnored private var measuring: Task<Void, Never>?

    public init() {}

    // MARK: - What the panel shows

    public var meters: [Meter] {
        [
            Meter(
                icon: .storage, title: "Disk",
                value: disk.map { "\(Bytes.text($0.free, unit: .file)) free" } ?? Self.measuringText,
                share: disk?.usedShare),
            Meter(
                icon: .broom, title: "Junk",
                value: projects == nil
                    ? Self.measuringText
                    : clearable < Self.least ? "Clean" : "\(Bytes.text(clearable, unit: .file)) to clean",
                short: projects == nil
                    ? Self.measuringText : clearable < Self.least ? "Clean" : Bytes.text(clearable, unit: .file)),
        ]
    }

    /// Only what comes back by itself, so simulators don't count.
    private var clearable: UInt64 {
        junk.values.reduce(0) { $0 + $1.bytes } + (projects ?? []).reduce(0) { $0 + $1.bytes }
    }

    public var rankings: [Ranking] {
        var rows = [
            (
                row(.caches, icon: .apps, title: "App caches", info: "Temporary files.\n\nApps make them again."),
                junk[.caches]?.bytes ?? 0
            )
        ]
        if hasPackages {
            rows.append(
                (
                    row(
                        .packages, icon: .package, title: "Package downloads",
                        info: "From npm, Homebrew, pip, Swift and more.\n\nDownloaded again when needed."),
                    junk[.packages]?.bytes ?? 0
                ))
        }
        rows.append((buildFiles, buildBytes))
        if simulators?.isEmpty == false { rows.append((simulatorData, simulatorBytes)) }
        // Largest first, once everything is measured, so rows don't jump about while it loads.
        let isMeasured = projects != nil && !junk.isEmpty
        return [
            Ranking(title: "Clear", length: rows.count, entries: isMeasured ? Self.largestFirst(rows) : rows.map(\.0))
        ]
    }

    /// Largest first; equal sizes keep their order.
    private static func largestFirst(_ rows: [(Ranking.Entry, UInt64)]) -> [Ranking.Entry] {
        rows.enumerated().sorted { ($0.element.1, $1.offset) > ($1.element.1, $0.offset) }.map(\.element.0)
    }

    private var buildBytes: UInt64 { (projects ?? []).reduce(junk[.xcode]?.bytes ?? 0) { $0 + $1.bytes } }
    private var simulatorBytes: UInt64 { (simulators ?? []).reduce(0) { $0 + $1.bytes } }

    public var notices: [Notice] { error.map { [Notice($0)] } ?? [] }

    private func row(_ kind: Junk, icon: Icon, title: String, info: String? = nil) -> Ranking.Entry {
        let bytes = junk[kind]?.bytes ?? 0
        return Ranking.Entry(
            id: title, glyph: .icon(icon), title: title, value: value(bytes, isInUse: junk[kind]?.isInUse), info: info,
            action: bytes < Self.least
                ? nil
                : Action("Clear") { [self] in
                    clear(title) {
                        kind.clear(in: Self.home) ? nil : "Some \(title.lowercased()) is in use, so it stayed"
                    }
                }, isBusy: clearing[title] != nil)
    }

    private var buildFiles: Ranking.Entry {
        var rows =
            hasXcode
            ? [
                (
                    row(
                        .xcode, icon: .hammer, title: "Xcode build data",
                        info:
                            "Build files for every project opened in Xcode. Xcode itself stays.\n\nMade again by the next build."
                    ), junk[.xcode]?.bytes ?? 0
                )
            ] : []
        rows += (projects ?? []).map { project in
            let entry = Ranking.Entry(
                id: project.id, glyph: .icon(.folders), title: project.root.lastPathComponent,
                detail: project.folders.isEmpty ? project.inUse : Self.kinds(project),
                value: value(project.bytes, isInUse: project.isInUse),
                action: project.bytes < Self.least
                    ? nil
                    : Action("Clear") { [self] in
                        clear(project.id) {
                            project.clear(in: Self.home).map { "\(project.root.lastPathComponent) stayed. \($0)" }
                        }
                    }, isBusy: clearing[project.id] != nil)
            return (entry, project.bytes)
        }
        let items = Self.largestFirst(rows)
        let bytes = buildBytes
        return Ranking.Entry(
            id: "Build files", glyph: .icon(.hammer), title: "Build files",
            value: projects == nil
                ? Self.measuringText : value(bytes, isInUse: items.contains { $0.value == "In use" }),
            info: "Made by Xcode, Swift, Next.js, npm and Rust.\n\nMade again by the next build.",
            items: Ranking(title: "Build files", length: items.count, entries: items))
    }

    private var simulatorData: Ranking.Entry {
        let items = (simulators ?? []).map { simulator in
            Ranking.Entry(
                id: simulator.id, glyph: .icon(.phone), title: simulator.name, detail: simulator.system,
                value: simulator.isRunning ? "In use" : Bytes.text(simulator.bytes, unit: .file),
                action: simulator.isRunning
                    ? nil
                    : Action("Erase", confirmation: "Erase for good?") { [self] in
                        clear(simulator.id) { simulator.erase() ? nil : "Couldn’t erase \(simulator.name). Try again" }
                    }, isBusy: clearing[simulator.id] != nil)
        }
        return Ranking.Entry(
            id: "Simulators", glyph: .icon(.phone), title: "Simulators",
            value: Bytes.text((simulators ?? []).reduce(0) { $0 + $1.bytes }, unit: .file),
            info: "Apps and data inside iOS simulators.\n\nErasing deletes them for good.",
            items: Ranking(title: "Simulators", length: items.count, entries: items))
    }

    private static let measuringText = "…"

    private func value(_ bytes: UInt64, isInUse: Bool?) -> String {
        guard let isInUse else { return Self.measuringText }
        return bytes >= Self.least ? Bytes.text(bytes, unit: .file) : isInUse ? "In use" : "Clean"
    }

    /// Exactly what goes, by folder: "node_modules, .next".
    private static func kinds(_ project: Project) -> String? {
        let names = project.folders.map { folder in
            // A folder named by its project says little alone, such as `rust` in `.build`.
            let parent = folder.deletingLastPathComponent().lastPathComponent
            return parent == ".build" ? ".build/\(folder.lastPathComponent)" : folder.lastPathComponent
        }
        let unique = names.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        return unique.isEmpty ? nil : unique.joined(separator: ", ")
    }

    // MARK: - Measuring and clearing

    public var isIdle: Bool { clearing.isEmpty }

    public func panelDidOpen() {
        guard measuring == nil, clearing.isEmpty else { return }
        measuring = Task {
            let isFresh = projectsMeasured.map { $0.duration(to: .now) < Self.shelfLife } ?? false
            await measure(projects: !isFresh)
            measuring = nil
        }
    }

    private func measure(projects includesProjects: Bool = true) async {
        disk = await Self.background { _ in Disk() }
        async let junk = Self.background { home in
            Dictionary(uniqueKeysWithValues: Junk.allCases.map { ($0, $0.read(in: home)) })
        }
        async let projects = includesProjects ? Self.background { Project.all(in: $0) } : self.projects
        async let simulators = Self.background { Simulator.all(in: $0) }
        self.junk = await junk
        self.simulators = await simulators
        self.projects = await projects
        if includesProjects { projectsMeasured = .now }
    }

    /// `work` says why something stayed, or nil when it all went. Measured again after, so the list never claims
    /// space that wasn't freed.
    private func clear(_ row: String, _ work: @escaping @Sendable () -> String?) {
        guard clearing[row] == nil else { return }
        error = nil
        clearing[row] = Task {
            error = await Self.background { _ in work() }
            await measure()
            clearing[row] = nil
        }
    }

    /// Quitting waits for a clear under way, so no folder is left half deleted.
    public func shutdown() async throws {
        for task in clearing.values { await task.value }
    }

    private nonisolated static func background<Value: Sendable>(
        _ work: @escaping @Sendable (URL) -> Value
    ) async -> Value {
        await Task.detached(priority: .utility) { work(home) }.value
    }
}
