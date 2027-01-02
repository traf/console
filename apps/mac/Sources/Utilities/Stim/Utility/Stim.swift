import AppKit
import ConsoleKit
import IOKit.pwr_mgt
import Observation

/// One awake session per application. Off is reported only after helper restoration is acknowledged.
@MainActor @Observable
public final class Stim {
    enum Mode { case off, stim, plus }
    private(set) var mode: Mode = .off
    private(set) var busy = false
    private(set) var restorationPending = false
    var error: String?
    private var assertions: [IOPMAssertionID] = []
    private let helper: any StimPlusConnection
    /// Permission for the Stim+ helper to run; Stim+ turns on by itself once it's granted.
    let access: PermissionRequest
    private let createAssertion: (String) throws -> IOPMAssertionID
    private let releaseAssertion: (IOPMAssertionID) throws -> Void
    /// What the power manager says, the final word on whether sleep is back on when the helper can't be asked.
    private let isSleepDisabled: () -> Bool
    private let lidWantsSleep: () -> Bool
    private let sleepMac: () -> Void
    /// Long enough for a phone to hear that Stim+ is off, or for it to be switched back on.
    private let lidDelay: Duration
    private var generation = 0
    private var quitting = false
    private let battery = Battery()
    /// Other apps keeping the Mac awake, re-read while the panel is open.
    private(set) var elsewhere = Elsewhere()
    private var watching: Task<Void, Never>?
    /// When Console last changed sleep itself. A reading started before that may still show Console's own Stim+ as
    /// another app's, so it's dropped.
    @ObservationIgnored private var changedAt = ContinuousClock.now
    private static let watchInterval = Duration.seconds(2)
    /// When a timed session ends by itself; nil until turned off.
    private(set) var endsAt: Date?
    @ObservationIgnored private var ending: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    public convenience init() { self.init(helper: StimPlus()) }

    init(
        helper: any StimPlusConnection,
        createAssertion: @escaping (String) throws -> IOPMAssertionID = Stim.createAssertion,
        releaseAssertion: @escaping (IOPMAssertionID) throws -> Void = Stim.releaseAssertion,
        isSleepDisabled: @escaping () -> Bool = Elsewhere.isSleepDisabled,
        lidWantsSleep: @escaping () -> Bool = Lid.wantsSleep,
        sleepMac: @escaping () -> Void = Lid.sleep,
        lidDelay: Duration = .seconds(2)
    ) {
        self.helper = helper
        self.isSleepDisabled = isSleepDisabled
        self.lidWantsSleep = lidWantsSleep
        self.sleepMac = sleepMac
        self.lidDelay = lidDelay
        access = PermissionRequest(helper.permission)
        self.createAssertion = createAssertion
        self.releaseAssertion = releaseAssertion
        // The helper ended on its own. It turns sleep back on as it goes; Stim's own hold stays, so Stim stays on.
        helper.onDisconnect = { [weak self] in
            guard let self, self.mode == .plus else { return }
            if self.isSleepDisabled() {
                self.restorationPending = true
                self.error = "Stim+ quit. Switch it off to let your Mac sleep again"
            } else {
                self.mode = .stim
                self.error = "Stim+ stopped unexpectedly. Stim is still on"
                self.sleepIfClosed()
            }
        }
        battery.onChange = { [weak self] in self?.guardBattery() }
        watchPower()
    }

    /// Low Power Mode asks the Mac to save energy, so Stim steps aside. A closed Mac that's getting too hot is
    /// likely in a bag, so Stim+ ends and lets it sleep, keeping Stim for when the lid opens.
    private func watchPower() {
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { [weak self] in
                    guard let self, ProcessInfo.processInfo.isLowPowerModeEnabled, self.mode != .off else { return }
                    Task {
                        await self.select(.off)
                        if self.mode == .off { self.error = "Stim turned off for Low Power Mode" }
                    }
                }
            },
            center.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) {
                _ in
                MainActor.assumeIsolated { [weak self] in
                    guard let self, self.mode == .plus,
                        ProcessInfo.processInfo.thermalState.rawValue
                            >= ProcessInfo.ThermalState.serious.rawValue
                    else { return }
                    Task {
                        await self.select(.stim)
                        if self.mode == .stim { self.error = "Stim+ turned off because your Mac is too hot" }
                    }
                }
            },
        ]
    }

    /// Turns `mode` on for a while, then everything off by itself.
    func select(_ next: Mode, for duration: Duration) async {
        await select(next)
        guard mode == next else { return }
        let end = Date.now.addingTimeInterval(TimeInterval(duration.components.seconds))
        endsAt = end
        ending = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled, let self, self.endsAt == end else { return }
            await self.select(.off)
        }
    }

    /// Keeps the session on until it's turned off, instead of ending at a set time.
    func keepOn() {
        ending?.cancel()
        endsAt = nil
    }

    func watchElsewhere() {
        watching?.cancel()
        watching = Task { [weak self] in
            while !Task.isCancelled {
                await self?.readElsewhere()
                try? await Task.sleep(for: Self.watchInterval)
            }
        }
    }

    func readElsewhere() async {
        let started = ContinuousClock.now
        let reading = await Task.detached(priority: .utility) { Elsewhere.read() }.value
        guard !Task.isCancelled, started > changedAt, reading != elsewhere else { return }
        elsewhere = reading
    }

    func stopWatchingElsewhere() {
        watching?.cancel()
        watching = nil
    }

    /// Ends another process's hold on the display. Only `caffeinate`, whose whole job is this, is stopped.
    func stopCaffeinate(_ holder: Elsewhere.Holder) {
        // One started with sudo can't be stopped from here, so the card stays as it is.
        guard holder.isCaffeinate, kill(holder.pid, SIGTERM) == 0 else { return }
        changedAt = .now
        elsewhere.display = nil
    }

    func select(_ next: Mode) async {
        guard !quitting, !busy || next == .off else { return }
        keepOn()
        if next != .plus { access.cancel() }
        generation += 1
        let request = generation
        busy = true
        defer { if request == generation { busy = false } }
        error = nil
        if next == .off { _ = await stop(); return }
        // Stim+ off, Stim on: only the lid setting changes, and the Mac is kept awake throughout.
        if mode == .plus, next == .stim {
            if await stopPlus() { mode = .stim }
            return
        }
        // Stim+ adds to Stim, so one that can't start leaves Stim as it was.
        let keepsStim = mode == .stim && next == .plus
        do {
            if next == .plus {
                guard try await helper.prepare() else { return access.ask(then: turnOnPlus) }
            }
            if !keepsStim {
                guard await stop(), request == generation, !quitting else { return }
                // Both modes keep the display and the Mac awake; Stim+ adds lid-closed operation, so an external display
                // stays lit in clamshell. The built-in panel is off with the lid closed whatever the assertion says.
                for type in [
                    kIOPMAssertionTypePreventUserIdleDisplaySleep, kIOPMAssertionTypePreventUserIdleSystemSleep,
                ] {
                    assertions.append(try createAssertion(type))
                }
            }
            guard request == generation, !quitting else { return }
            if next == .plus {
                mode = .plus
                try await helper.start()
            }
            guard request == generation, !quitting else { return }
            restorationPending = false
            mode = next
            Task { self.guardBattery() }  // After `busy` clears.
        } catch {
            guard request == generation else { return }
            let startError = Problem.text(for: error, or: "Stim+ couldn’t start. Try again")
            if keepsStim {
                guard await stopPlus(), request == generation else { return }
                mode = .stim
                self.error = startError
            } else if await stop() {
                self.error = startError
            }
        }
    }

    /// What waiting for the helper's permission leads to.
    func turnOnPlus() async { await select(.plus) }

    /// Ends everything: Stim+ first, so the Mac stays awake until sleep is back on, then Stim's own hold.
    @discardableResult func stop() async -> Bool {
        guard await stopPlus() else { return false }
        let isReleased = releaseAssertions()
        mode = isReleased ? .off : .stim
        return isReleased
    }

    /// Turns sleep back on. When the helper can't be reached (it was turned off in Login Items, or Console moved),
    /// the power manager is asked instead: sleep back on is what matters.
    private func stopPlus() async -> Bool {
        let wasOn = mode == .plus
        do {
            try await helper.stop()
        } catch {
            guard !isSleepDisabled() else {
                restorationPending = true
                mode = .plus
                self.error = "Couldn’t turn sleep back on. Switch Stim+ off to retry"
                return false
            }
        }
        changedAt = .now
        elsewhere.sleepDisabled = false
        restorationPending = false
        if wasOn { sleepIfClosed() }
        return true
    }

    /// Stim+ was all that kept a closed Mac awake. Stim stays on for when the lid opens.
    private func sleepIfClosed() {
        Task {
            try? await Task.sleep(for: lidDelay)
            guard mode != .plus, !isSleepDisabled(), lidWantsSleep() else { return }
            sleepMac()
        }
    }

    /// Ends any session before quit. Throws when sleep restoration can't be confirmed, which cancels the quit.
    public func shutdown() async throws {
        quitting = true
        access.cancel()
        generation += 1  // Late start replies may never restart a session during quit.
        busy = true
        let restored = await stop()
        busy = false
        guard !restored else { return }
        quitting = false
        throw NSError(
            domain: "Stim", code: 1,
            userInfo: [NSLocalizedDescriptionKey: error ?? "Switch Stim+ off before quitting"])
    }

    /// A closed Mac that can't sleep would run its battery flat, possibly in a bag, so Stim+ ends at a low charge.
    private func guardBattery() {
        guard mode == .plus, !busy, let level = battery.dischargingLevel, level <= Battery.floor else { return }
        // Only the lid setting goes: with the lid open, the Mac keeps to Stim.
        Task {
            await select(.stim)
            if mode == .stim { error = "Stim+ turned off at \(level)% battery" }
        }
    }

    private func releaseAssertions() -> Bool {
        var remaining: [IOPMAssertionID] = []
        for assertion in assertions {
            do { try releaseAssertion(assertion) } catch {
                remaining.append(assertion)
                self.error = "Couldn’t let your Mac sleep. Switch Stim off to retry"
            }
        }
        assertions = remaining
        return remaining.isEmpty
    }

    nonisolated private static func releaseAssertion(_ assertion: IOPMAssertionID) throws {
        let result = IOPMAssertionRelease(assertion)
        guard result == kIOReturnSuccess else { throw NSError(domain: "Stim", code: Int(result)) }
    }

    nonisolated private static func createAssertion(_ type: String) throws -> IOPMAssertionID {
        var assertion: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(
            type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "Console Stim" as CFString, &assertion)
        guard result == kIOReturnSuccess else {
            throw NSError(
                domain: "Stim", code: Int(result),
                userInfo: [NSLocalizedDescriptionKey: "Couldn’t keep your Mac awake"])
        }
        return assertion
    }
}
