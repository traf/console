import ConsoleKit
import Foundation
import Observation
import Security

/// Keeps Console current from its GitHub releases. It checks the latest release at launch, every few hours and
/// when the panel opens (at most every five minutes). A newer version downloads and is checked quietly: it has to be
/// Console, signed by the same team. Then it installs by itself while Console is idle, unless automatic updates
/// are off; until then the header shows "Update available", which installs it now. With the download done, that only takes a moment: utilities let go of
/// what they hold, Console quits, and a small helper swaps the app in place and reopens it where it left off. Builds
/// that can't replace themselves (`.build`, a mounted disk image, a read-only copy) never offer it.
/// Releases are tagged `v<version>`.
@MainActor
@Observable
final class Updater {
    enum State: Equatable { case current, available, updating }

    private(set) var state = State.current
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    @ObservationIgnored private var checkedAt = Date.distantPast
    @ObservationIgnored private var isChecking = false
    /// The new version, downloaded and ready to swap in.
    @ObservationIgnored private var download: Download?

    static let repository = "traf/console"
    private static let latest = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
    /// What changed in this version.
    var changes: URL { URL(string: "https://github.com/\(Self.repository)/releases/tag/v\(version)")! }
    nonisolated private static let asset = "Console.zip"
    nonisolated private static let folder = "console-update-"
    private static let every: Duration = .seconds(6 * 60 * 60)
    private static let atMostEvery: TimeInterval = 5 * 60

    /// What Console does around an update.
    struct Host {
        /// Nothing is running, so a restart goes unnoticed while the panel is closed.
        let isIdle: @MainActor () -> Bool
        /// Launch arguments that bring back what's running now.
        let resumption: @MainActor () -> [String]
        /// Lets go of everything and quits. False when something couldn't, so Console stays.
        let quit: @MainActor () async -> Bool
    }

    /// Installing by itself. Off, a new version still downloads and the header offers it.
    @ObservationIgnored private let automatic = Switch(id: "updates", startsOn: true, turnOn: {}, turnOff: {})

    var card: Card {
        automatic.card(glyph: .icon(.package), title: "Automatic updates", detail: "Install when nothing’s running")
    }

    @ObservationIgnored private let host: Host
    @ObservationIgnored private var isPanelOpen = false

    init(host: Host) {
        self.host = host
        guard Self.canReplace else { return }
        Task { [weak self] in
            while let self {
                await self.check()
                try? await Task.sleep(for: Self.every)
            }
        }
    }

    /// The panel opened: look again if the last look is over five minutes old.
    func panelDidOpen() {
        isPanelOpen = true
        guard Self.canReplace, Date.now.timeIntervalSince(checkedAt) > Self.atMostEvery else { return }
        Task { await check() }
    }

    func panelDidClose() {
        isPanelOpen = false
        updateIfIdle()
    }

    private func updateIfIdle() {
        guard automatic.isOn, !isPanelOpen, host.isIdle() else { return }
        update()
    }

    /// Swaps in the downloaded version and relaunches. If Console can't quit, the badge returns so the user can retry;
    /// if the download is no longer good, it's dropped and the next check gets a new one.
    func update() {
        guard state == .available, let download else { return }
        state = .updating
        Task {
            do {
                let helper = try await Task.detached(priority: .userInitiated) { [arguments = host.resumption()] in
                    try Self.swap(download, arguments: arguments)
                }.value
                guard await !host.quit() else { return }
                // The helper mustn't swap the app at some later quit.
                helper.terminate()
                state = .available
            } catch {
                Log.update.error("Couldn't install \(download.version): \(error)")
                self.download = nil
                state = .current
            }
        }
    }

    private func check() async {
        guard !isChecking, state != .updating else { return }
        isChecking = true
        defer { isChecking = false }
        checkedAt = .now
        guard let release = await Self.fetchLatest(),
            release.version.compare(download?.version ?? version, options: .numeric) == .orderedDescending
        else { return updateIfIdle() }
        do {
            let new = try await Self.download(release)
            guard state != .updating else { return }
            download = new
            state = .available
            updateIfIdle()
        } catch {
            Log.update.error("Couldn't download \(release.version): \(error)")
        }
    }

    // MARK: - Release

    private struct Release: Sendable {
        let version: String
        let zip: URL
    }

    private struct Payload: Decodable {
        let tag_name: String
        let assets: [Asset]
        struct Asset: Decodable {
            let name: String
            let browser_download_url: URL
        }
    }

    private static func fetchLatest() async -> Release? {
        var request = URLRequest(url: latest)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (data, _) = try? await URLSession.shared.data(for: request),
            let payload = try? JSONDecoder().decode(Payload.self, from: data),
            let zip = payload.assets.first(where: { $0.name == asset })?.browser_download_url
        else { return nil }
        let tag = payload.tag_name
        return Release(version: tag.hasPrefix("v") ? String(tag.dropFirst()) : tag, zip: zip)
    }

    /// Where it runs from keeps it from updating: macOS's temporary copy of a download, or a disk image. Settings
    /// says so, instead of updates quietly never coming.
    static var needsMove: Bool {
        let path = Bundle.main.bundlePath
        return path.contains("/AppTranslocation/") || path.hasPrefix("/Volumes/")
    }

    /// Only an installed `.app` the user can write to can replace itself.
    private static var canReplace: Bool {
        let app = Bundle.main.bundleURL
        // A copy without a team, such as one built without a certificate, has nothing to check an update against.
        guard app.pathExtension == "app", team(of: app) != nil else { return false }
        let path = app.path
        // The folder it's in has to be writable too, since the swap removes and renames the app there.
        return !path.contains("/.build/") && !path.hasPrefix("/Volumes/")
            && FileManager.default.isWritableFile(atPath: path)
            && FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path)
    }

    // MARK: - Install

    private struct Failure: Error {}

    /// A new version, unpacked in its own temporary folder.
    private struct Download: Sendable {
        let version: String
        let folder: URL
        var app: URL { folder.appending(path: "Console.app") }
    }

    nonisolated private static func download(_ release: Release) async throws -> Download {
        let files = FileManager.default
        // One left by an earlier check, or by quitting before it was installed.
        let temporary = files.temporaryDirectory
        for name in (try? files.contentsOfDirectory(atPath: temporary.path)) ?? [] where name.hasPrefix(folder) {
            try? files.removeItem(at: temporary.appending(path: name))
        }
        let new = Download(
            version: release.version,
            folder: temporary.appending(path: folder + UUID().uuidString, directoryHint: .isDirectory))
        try files.createDirectory(at: new.folder, withIntermediateDirectories: true)
        do {
            let (file, response) = try await URLSession.shared.download(from: release.zip)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw Failure()
            }
            let zip = new.folder.appending(path: asset)
            try files.moveItem(at: file, to: zip)
            try run("/usr/bin/ditto", "-x", "-k", zip.path, new.folder.path)
            try files.removeItem(at: zip)
            try check(new)
            return new
        } catch {
            try? files.removeItem(at: new.folder)
            throw error
        }
    }

    /// The new copy must be Console itself, at least this version, signed by the team that signed this one for
    /// distribution, and notarized by Apple: a development build from the same team doesn't pass.
    /// Returns what it was held to, for the helper to check the copy it puts in place.
    @discardableResult
    nonisolated private static func check(_ download: Download) throws -> String {
        let info = NSDictionary(contentsOf: download.app.appending(path: "Contents/Info.plist"))
        guard let identifier = Bundle.main.bundleIdentifier, info?["CFBundleIdentifier"] as? String == identifier,
            let version = info?["CFBundleShortVersionString"] as? String,
            version.compare(download.version, options: .numeric) != .orderedAscending,
            let team = team(of: Bundle.main.bundleURL)
        else { throw Failure() }
        let requirement = """
            identifier "\(identifier)" and anchor apple generic \
            and certificate leaf[subject.OU] = "\(team)" and notarized
            """
        try verify(download.app, requirement: requirement)
        return requirement
    }

    /// Starts the helper that swaps the new app in once Console has quit. It may have waited for hours, so it's
    /// checked again first, before quarantine is removed: nothing unchecked ever loses it. The helper checks its own
    /// copy too, and is passed to bash rather than saved as a file, so nothing can be slipped in while it waits.
    nonisolated private static func swap(_ download: Download, arguments: [String]) throws -> Process {
        let requirement = try check(download)
        try run("/usr/bin/xattr", "-cr", download.app.path)
        let script = """
            set -euo pipefail
            APP="$1"; NEW="$2"; PID="$3"; WORK="$4"; REQUIREMENT="$5"
            shift 5
            while kill -0 "$PID" 2>/dev/null; do sleep 0.05; done
            # Whatever happens below, Console opens again: the new one, or the old one if the swap failed.
            trap 'open -g "$APP" --args "$@"' EXIT
            # Copy beside the old app first, so a failed copy leaves the old one in place. Then swap by renaming, which is
            # one step each, and put the old one back if the new one can't move in.
            rm -rf "$APP.new"
            /usr/bin/ditto "$NEW" "$APP.new"
            if ! /usr/bin/codesign --verify --deep --strict -R="$REQUIREMENT" "$APP.new"; then rm -rf "$APP.new" "$WORK"; exit 1; fi
            mv "$APP" "$WORK/Console.old.app"
            if mv "$APP.new" "$APP"; then rm -rf "$WORK"; else mv "$WORK/Console.old.app" "$APP"; fi
            """
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/bash")
        helper.arguments =
            [
                "-c", script, "console-update", Bundle.main.bundleURL.path, download.app.path,
                String(ProcessInfo.processInfo.processIdentifier), download.folder.path,
                requirement,
            ] + arguments
        helper.standardInput = FileHandle.nullDevice
        helper.standardOutput = FileHandle.nullDevice
        helper.standardError = FileHandle.nullDevice
        try helper.run()
        return helper
    }

    /// Checks the whole app, nested code and every architecture included, against `requirement`.
    nonisolated private static func verify(_ app: URL, requirement text: String) throws {
        var code: SecStaticCode?
        var requirement: SecRequirement?
        let flags = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckNestedCode | kSecCSCheckAllArchitectures)
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
            SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess,
            SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess
        else { throw Failure() }
    }

    /// The Apple team that signed the app at `url`, or nil for an ad-hoc or unsigned build.
    nonisolated private static func team(of url: URL) -> String? {
        var code: SecStaticCode?
        var info: CFDictionary?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code,
            SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess
        else { return nil }
        return (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String
    }

    nonisolated private static func run(_ path: String, _ arguments: String...) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure() }
    }
}
