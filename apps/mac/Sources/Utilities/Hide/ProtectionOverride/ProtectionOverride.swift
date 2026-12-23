import AppKit
import ConsoleKit
import Observation

/// The System & App Protection Override indicator: the Live Activity macOS shows for apps with that permission,
/// and the menu bar icon it falls back to. SIP stays on and no system files change: it edits the user's own
/// Accessibility and Control Center preferences, and restores them when switched off.
@MainActor @Observable
final class ProtectionOverride: Element {
    private static let hiddenAppsKey = "hide.protectionOverride.hiddenApps"
    private var timer: Timer?
    @ObservationIgnored private lazy var control = Switch(
        id: "protectionOverride", permission: SettingsAccess.permission,
        turnOn: { [unowned self] in
            try await Self.needAccess()
            try await apply(flip: true)
            watch()
        },
        turnOff: { [unowned self] in
            try await Self.needAccess()
            try await restore()
        },
        resume: { [unowned self] in
            try await Self.needAccess()
            try await apply(flip: true)
            watch()
        },
        // Already hidden by another app or Terminal shows as on, and switching that off brings the icon back.
        read: { await Task.detached { OverrideIcon.isHidden }.value })

    /// Uses the access picked before, then starts the switch, which resumes what was left on or waiting.
    init() {
        SettingsAccess.restore()
        _ = control
    }

    func refresh() async { await control.refresh() }

    /// Checked off the main thread: it reads a folder and may start `defaults`.
    private static func needAccess() async throws {
        guard await Task.detached(operation: { SettingsAccess.isGranted }).value else {
            throw Switch.PermissionNeeded()
        }
    }

    /// Hiding and restoring both rewrite the same settings, so they run one at a time: a hide still running when
    /// the user switches off would otherwise land after the restore.
    private var last: Task<Void, any Error>?

    private func serially(_ work: @escaping @Sendable () throws -> Void) async throws {
        let previous = last
        let task = Task.detached {
            _ = await previous?.result
            try work()
        }
        last = task
        try await task.value
    }

    private func restore() async throws {
        timer?.invalidate()
        timer = nil
        icon.stop()
        let apps = UserDefaults.standard.stringArray(forKey: Self.hiddenAppsKey) ?? []
        do {
            try await serially {
                guard LiveActivities.show(apps) else { throw Problem("Couldn’t show Live Activities. Try again") }
                try OverrideIcon.restore()
            }
        } catch {
            // Still on, so keep it hidden.
            watch()
            throw error
        }
        UserDefaults.standard.removeObject(forKey: Self.hiddenAppsKey)
    }

    /// Hides any new Live Activities and keeps the icon disallowed. Apps it hid are remembered for restore
    /// even when the icon step fails.
    private func apply(flip: Bool) async throws {
        let key = Self.hiddenAppsKey
        try await serially {
            let hidden = LiveActivities.hideAll()
            // Remembered even when the icon step fails, so they're shown again on restore.
            let saved = UserDefaults.standard.stringArray(forKey: key) ?? []
            UserDefaults.standard.set(saved + hidden.filter { !saved.contains($0) }, forKey: key)
            try OverrideIcon.hide(flip: flip)
        }
    }

    /// The processes that draw the icon. When either restarts the icon comes back whatever the settings say, and
    /// only allowing then disallowing it (the flip) removes it again. Seen without any permission, unlike the icon.
    private static let agents = ["com.apple.MenuBarAgent", "com.apple.accessibility.AXVisualSupportAgent"]
    private var agentsSeen: [pid_t] = []

    private static func agentProcesses() -> [pid_t] {
        agents.compactMap {
            NSRunningApplication.runningApplications(withBundleIdentifier: $0).first?.processIdentifier
        }
    }

    /// A new icon ignores the settings until they change, so each one needs its own flip.
    @ObservationIgnored private lazy var icon = IconWatcher { [weak self] in self?.iconShown() }
    private var isFlipping = false
    private var lastShown = Date.distantPast

    private func iconShown() {
        lastShown = .now
        // A flip already under way removes this icon too.
        guard control.isOn, !isFlipping else { return }
        Log.settings.notice("icon: macOS showed it again; hiding it")
        isFlipping = true
        Task {
            defer { isFlipping = false }
            // Again if another came too late for the flip to catch.
            repeat {
                do { try await apply(flip: true) } catch {
                    Log.settings.error("icon: couldn't hide it again: \(error.localizedDescription, privacy: .public)")
                    return
                }
            } while control.isOn && lastShown.timeIntervalSinceNow > -0.5
        }
    }

    /// Apps gain Protection Override over time; re-check quietly so their Live Activities stay hidden too.
    private func watch() {
        icon.start()
        timer?.invalidate()
        agentsSeen = Self.agentProcesses()
        let timer = Timer(timeInterval: 15, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.control.isOn else { return }
                self.icon.start()
                let agents = Self.agentProcesses()
                let restarted = agents != self.agentsSeen
                if (try? await self.apply(flip: restarted)) != nil { self.agentsSeen = agents }
            }
        }
        // A few seconds either way is fine, and lets macOS group the wake-ups.
        timer.tolerance = 3
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
}

extension ProtectionOverride {
    /// macOS's own Protection Override symbol, from the agent that shows it, so the card matches the menu bar.
    private static let symbol: Glyph = {
        let agent =
            "/System/Library/PrivateFrameworks/UniversalAccess.framework/Versions/A/Resources/AXVisualSupportAgent.app"
        return Bundle(path: agent)?.image(forResource: "autonomous-control").map(Glyph.image) ?? .icon(.eyeSlash)
    }()

    var card: Card {
        control.card(
            glyph: Self.symbol, title: "Hide override icon",
            detail: "Protection Override")
    }

    var notices: [Notice] { control.notices }
}
