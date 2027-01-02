import Foundation
import Observation

/// A setting that stays the way the user left it, across quits, updates and restarts. It owns everything that's
/// easy to get wrong one feature at a time: saving its state, waiting for a permission and carrying on waiting after
/// a restart, showing progress and errors, and following changes made outside Console.
///
/// A feature supplies only what turning it on and off does. Anything meant to end when Console quits, such as Stim,
/// isn't one of these.
@MainActor @Observable
public final class Switch {
    /// Thrown by `turnOn` when macOS won't allow it yet. The guide opens, and it's tried again once allowed.
    public struct PermissionNeeded: Error {
        public init() {}
    }

    public typealias Change = @MainActor () async throws -> Void

    private static let fallback = "That didn’t work. Try again"

    private enum State: String { case off, waiting, on }

    private let key: String
    @ObservationIgnored private let defaults: UserDefaults
    private let turnOn: Change
    private let turnOff: Change
    private let abandon: Change
    private let resume: Change
    private let read: (@MainActor () async -> Bool)?
    private let access: PermissionRequest?
    private var state: State { didSet { defaults.set(state.rawValue, forKey: key) } }
    /// Where a change under way is heading, so the switch moves at once.
    private var target: Bool?
    private var error: String?
    /// What's waiting for the permission while the switch stays on: switching off, or picking up after a launch.
    /// The notice offers the permission and finishes it.
    private var blocked: (@MainActor () async -> Void)?

    public var isOn: Bool { state == .on }

    /// - Parameters:
    ///   - id: Names the saved state; never change it once released.
    ///   - startsOn: Whether it's on until the user says otherwise.
    ///   - permission: What the changes may need. Any of them throws `PermissionNeeded` when it does, and it's
    ///     asked for, then tried again.
    ///   - turnOn, turnOff: Make the change, or throw a `Problem` saying what went wrong; the switch then stays as
    ///     it was.
    ///   - abandon: Undoes what `turnOn` started when the user stops waiting for the permission.
    ///   - resume: Runs at launch when it was left on, for anything that has to run while Console does.
    ///   - read: What macOS has now, for settings that can change outside Console.
    ///   - defaults: Where its state is saved.
    public init(
        id: String, startsOn: Bool = false, permission: Permission? = nil, turnOn: @escaping Change,
        turnOff: @escaping Change,
        abandon: @escaping Change = {}, resume: @escaping Change = {}, read: (@MainActor () async -> Bool)? = nil,
        defaults: UserDefaults = .standard
    ) {
        key = "switch.\(id)"
        self.defaults = defaults
        self.turnOn = turnOn
        self.turnOff = turnOff
        self.abandon = abandon
        self.resume = resume
        self.read = read
        access = permission.map(PermissionRequest.init)
        state = defaults.string(forKey: key).flatMap(State.init) ?? (startsOn ? .on : .off)
        switch state {
        case .off: break
        case .waiting: access?.wait(then: start)
        // At launch: no dialogs out of nowhere, only the notice.
        case .on: Task { await resumeAgain() }
        }
    }

    public func card(glyph: Glyph, title: String, detail: String) -> Card {
        Card(
            glyph: glyph, title: title, detail: detail, isOn: target ?? (state != .off), isBusy: target != nil
        ) { [self] in toggle() }
    }

    public var notices: [Notice] {
        if state == .waiting, let access { return [access.notice(then: start)] }
        if let blocked, let access { return [access.notice(then: blocked)] }
        return error.map { [Notice($0)] } ?? []
    }

    /// Follows macOS, so a change made in Terminal or another app shows.
    public func refresh() async {
        guard let read, target == nil, state != .waiting else { return }
        let asked = state
        let actual = await read()
        // A click while macOS was answering is newer than its answer.
        guard target == nil, state == asked, actual != isOn else { return }
        state = actual ? .on : .off
        // Turned on elsewhere: whatever has to run while it's on starts now.
        if actual { await resumeAgain() }
    }

    private func toggle() {
        guard target == nil else { return }
        switch state {
        case .off: Task { await start() }
        case .waiting:
            access?.cancel()
            state = .off
            Task { await attempt(abandon) }
        case .on:
            Task { await stop() }
        }
    }

    private func start() async {
        target = true
        defer { target = nil }
        error = nil
        do {
            try await turnOn()
            state = .on
        } catch is PermissionNeeded {
            // Granted and still refused won't get better by waiting.
            guard let access, !access.permission.isGranted else {
                state = .off
                error = "macOS blocked the change. Reopen Console and try again"
                return
            }
            state = .waiting
            access.ask(then: start)
        } catch {
            state = .off
            self.error = Problem.text(for: error, or: Self.fallback)
        }
    }

    private func stop() async {
        target = false
        defer { target = nil }
        if await attempt(turnOff, prompting: true, retry: { [weak self] in await self?.stop() }) { state = .off }
    }

    private func resumeAgain() async {
        await attempt(resume, prompting: false) { [weak self] in await self?.resumeAgain() }
    }

    /// Makes a change, asking for the permission when it needs one: in a dialog when the user just asked for the
    /// change (`prompting`), otherwise through the notice. `retry` runs once it's allowed.
    @discardableResult private func attempt(
        _ change: Change, prompting: Bool = false, retry: (@MainActor () async -> Void)? = nil
    ) async -> Bool {
        error = nil
        blocked = nil
        do {
            try await change()
            return true
        } catch is PermissionNeeded {
            guard let access, let retry, !access.permission.isGranted else {
                error = "macOS blocked the change. Reopen Console and try again"
                return false
            }
            blocked = retry
            if prompting { access.ask(then: retry) } else { access.wait(then: retry) }
            return false
        } catch {
            self.error = Problem.text(for: error, or: Self.fallback)
            return false
        }
    }
}
