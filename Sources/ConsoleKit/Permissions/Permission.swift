import AppKit

/// A macOS permission a utility needs. Every utility asks the same way, through `PermissionRequest`: `request()`
/// has the app open System Settings and guide the user through it, and `granted()` waits for it. The guide works
/// out its steps from how the permission is `granting`, so a new one only has to describe itself here.
public struct Permission: Sendable {
    /// What the user has to do in System Settings.
    public enum Granting: Equatable, Sendable {
        /// Pick what Console may use in an Open dialog inside Console: no trip to System Settings.
        case picking
        /// Turn on the app's switch, already in the list. `landsOnApp` when the page's link scrolls the app's row
        /// to the top, so the guide can mark it.
        case switching(landsOnApp: Bool)
    }

    /// As System Settings spells it.
    public let name: String
    public let granting: Granting
    private let pane: String
    private let check: @Sendable () -> Bool
    /// Asks inside Console, for `.picking`.
    private let ask: (@MainActor @Sendable () -> Void)?

    init(
        name: String, granting: Granting, pane: String, check: @escaping @Sendable () -> Bool,
        ask: (@MainActor @Sendable () -> Void)? = nil
    ) {
        self.name = name
        self.granting = granting
        self.pane = pane
        self.check = check
        self.ask = ask
    }

    /// Access picked in Open dialogs, which `ask` shows. Prefer it to a System Settings permission whenever the
    /// files are known: it covers only those, and needs no restart.
    public static func picking(
        name: String, check: @escaping @Sendable () -> Bool, ask: @escaping @MainActor @Sendable () -> Void
    ) -> Permission {
        Permission(name: name, granting: .picking, pane: "", check: check, ask: ask)
    }

    public var isGranted: Bool { check() }

    /// The app's guide, set once at launch.
    @MainActor public static weak var presenter: (any PermissionPresenter)?

    @MainActor public func openPane() {
        if let url = URL(string: pane) { NSWorkspace.shared.open(url) }
    }

    @MainActor public func request() {
        if let ask { return ask() }
        guard let presenter = Self.presenter else { return openPane() }
        presenter.present(self)
    }

    /// Checks until granted or cancelled, then dismisses the guide: every second at first, while the user is likely
    /// granting it, then every 15. There's no time limit: the card shows on while waiting, and shouldn't switch
    /// itself off. Checks run off the main thread, since some start processes.
    @MainActor public func granted() async -> Bool {
        defer { Self.presenter?.dismiss(self) }
        let started = ContinuousClock.now
        while !Task.isCancelled {
            if await Task.detached(operation: check).value { return true }
            let isEarly = started.duration(to: .now) < .seconds(180)
            try? await Task.sleep(for: isEarly ? .seconds(1) : .seconds(15))
        }
        return isGranted
    }
}

/// Shows and hides the step-by-step guide for a permission being requested.
@MainActor public protocol PermissionPresenter: AnyObject {
    func present(_ permission: Permission)
    func dismiss(_ permission: Permission)
}

public extension Permission {
    /// Running a helper or opening at login, which macOS can hold until the user turns it on. Each has a status
    /// of its own to check.
    static func backgroundActivity(isGranted: @escaping @Sendable () -> Bool) -> Permission {
        let page = "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"
        guard #available(macOS 27.3, *) else {
            // Landing on the app is only known to work since 27.3, and the list had other names before.
            return Permission(
                name: "Login Items", granting: .switching(landsOnApp: false), pane: page, check: isGranted)
        }
        return Permission(
            name: "Background App Activity",
            granting: .switching(landsOnApp: true),
            // The part after the page is macOS's own ID for an app in this list ("2." marks an app).
            pane: page + "?BackgroundItems?identifier=2.\(Bundle.main.bundleIdentifier ?? "")",
            check: isGranted
        )
    }
}
