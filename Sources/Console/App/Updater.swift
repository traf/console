import AppKit
import Foundation
import Observation
import Security

/// Keeps Console current from its GitHub releases. It checks the latest release at launch, every few hours and
/// when the panel opens (at most every five minutes). A newer version installs by itself while Console is idle; until then the
/// header shows "Update available", which installs it now. Installing downloads `Console.zip`, checks it's Console
/// signed by the same team, quits (so Stim releases what it holds), and a small helper swaps the app in place and
/// reopens it. Builds that can't replace themselves (`.build`, a mounted disk image, a read-only copy) never offer it.
/// Releases are tagged `v<version>`.
@MainActor
@Observable
final class Updater {
    enum State: Equatable { case current, available(String), updating }

    private(set) var state = State.current
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    @ObservationIgnored private var checkedAt = Date.distantPast
    @ObservationIgnored private var release: Release?
    /// The helper waiting to swap the app in once Console quits.
    @ObservationIgnored private var installer: Process?

    static let repository = "traf/console"
    private static let latest = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
    /// What changed in this version.
    var changes: URL { URL(string: "https://github.com/\(Self.repository)/releases/tag/v\(version)")! }
    nonisolated private static let asset = "Console.zip"
    private static let every: Duration = .seconds(6 * 60 * 60)
    private static let atMostEvery: TimeInterval = 5 * 60

    /// The panel is closed and nothing is running, so a restart goes unnoticed.
    @ObservationIgnored private let isIdle: @MainActor () -> Bool
    @ObservationIgnored private var isPanelOpen = false
    /// One try per check, so an update that can't install isn't downloaded over and over.
    @ObservationIgnored private var hasTried = false

    init(isIdle: @escaping @MainActor () -> Bool) {
        self.isIdle = isIdle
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
        guard !hasTried, !isPanelOpen, isIdle(), case .available = state else { return }
        hasTried = true
        update(onlyIfIdle: true)
    }

    /// Installs the available update and relaunches. On any failure the badge returns so the user can retry.
    /// `onlyIfIdle` steps back if the user started something while it downloaded.
    func update(onlyIfIdle: Bool = false) {
        guard case .available = state, let release else { return }
        state = .updating
        Task {
            do {
                installer = try await Task.detached(priority: .userInitiated) { try await Self.install(release) }
                    .value
                guard !onlyIfIdle || (!isPanelOpen && isIdle()) else {
                    hasTried = false
                    return cancel()
                }
                NSApp.terminate(nil)
            } catch {
                state = .available(release.version)
            }
        }
    }

    private func check() async {
        checkedAt = .now
        guard state != .updating, let found = await Self.fetchLatest(),
            found.version.compare(version, options: .numeric) == .orderedDescending
        else { return }
        release = found
        state = .available(found.version)
        hasTried = false
        updateIfIdle()
    }

    /// Console isn't quitting after all (Stim+ couldn't turn sleep back on, or the user is busy), so the update waits,
    /// and the helper mustn't swap the app at some later quit.
    func cancel() {
        guard state == .updating, let release else { return }
        installer?.terminate()
        installer = nil
        state = .available(release.version)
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

    /// Downloads and checks the new app, then starts the helper that swaps it in once Console has quit.
    nonisolated private static func install(_ release: Release) async throws -> Process {
        let files = FileManager.default
        let work = files.temporaryDirectory.appending(
            path: "console-update-\(UUID().uuidString)", directoryHint: .isDirectory)
        try files.createDirectory(at: work, withIntermediateDirectories: true)
        var handedOff = false
        defer { if !handedOff { try? files.removeItem(at: work) } }

        let (download, response) = try await URLSession.shared.download(from: release.zip)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else { throw Failure() }
        let zip = work.appending(path: asset)
        try files.moveItem(at: download, to: zip)
        try run("/usr/bin/ditto", "-x", "-k", zip.path, work.path)

        // The new copy must be Console, at least this version, and signed by the team that signed this one.
        let app = work.appending(path: "Console.app")
        let info = NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"))
        guard info?["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier,
            let version = info?["CFBundleShortVersionString"] as? String,
            version.compare(release.version, options: .numeric) != .orderedAscending,
            let team = team(of: Bundle.main.bundleURL)
        else { throw Failure() }
        // Console itself, signed by this team for distribution, and notarized by Apple: a development build from
        // the same team doesn't pass. Checked before quarantine is removed, so nothing unchecked ever loses it.
        try verify(
            app,
            requirement: """
                identifier "\(Bundle.main.bundleIdentifier ?? "")" and anchor apple generic \
                and certificate leaf[subject.OU] = "\(team)" and notarized
                """)
        try run("/usr/bin/xattr", "-cr", app.path)

        // The running app can't overwrite itself, so a helper waits for Console to quit, swaps it, and reopens it.
        let script = work.appending(path: "apply.sh")
        try """
        #!/bin/bash
        set -euo pipefail
        APP="$1"; NEW="$2"; PID="$3"; WORK="$4"
        while kill -0 "$PID" 2>/dev/null; do sleep 0.05; done
        # Whatever happens below, Console opens again: the new one, or the old one if the swap failed.
        trap 'open -g "$APP"' EXIT
        # Copy beside the old app first, so a failed copy leaves the old one in place. Then swap by renaming, which is
        # one step each, and put the old one back if the new one can't move in.
        rm -rf "$APP.new"
        /usr/bin/ditto "$NEW" "$APP.new"
        mv "$APP" "$WORK/Console.old.app"
        if mv "$APP.new" "$APP"; then rm -rf "$WORK"; else mv "$WORK/Console.old.app" "$APP"; fi
        """.write(to: script, atomically: true, encoding: .utf8)
        try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/bash")
        helper.arguments = [
            script.path, Bundle.main.bundleURL.path, app.path,
            String(ProcessInfo.processInfo.processIdentifier), work.path,
        ]
        helper.standardInput = FileHandle.nullDevice
        helper.standardOutput = FileHandle.nullDevice
        helper.standardError = FileHandle.nullDevice
        try helper.run()
        handedOff = true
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
