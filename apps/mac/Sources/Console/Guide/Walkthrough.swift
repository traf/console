import Foundation

/// Whether the user is still where the guide can point. It has no windows or timers of its own: `Guide` tells it
/// what's on screen and where the user clicked, so wrong turns can be tested (`WalkthroughTests`).
@MainActor
struct Walkthrough {
    /// The user scrolled, resized or went elsewhere in Settings, so the row may not be where it was.
    private(set) var isLost = false
    /// Settings was closed, minimized or left on another Space.
    private(set) var isAway = false

    private var last: NSRect?
    private var lastSeen: ContinuousClock.Instant

    /// Long enough for one window to replace another; gone for longer, it was closed.
    private static let patience = Duration.seconds(2)

    init(at now: ContinuousClock.Instant = .now) { lastSeen = now }

    mutating func see(_ windows: SystemSettings.Windows, at now: ContinuousClock.Instant = .now) {
        defer { last = windows.main }
        if windows.main != nil { lastSeen = now }
        isAway = lastSeen.duration(to: now) > Self.patience
        // Resizing can scroll the row away.
        if let last, let main = windows.main, last.size != main.size { isLost = true }
    }

    /// Anywhere on the page is fine; the sidebar and the back button lead away from it.
    mutating func click(at point: NSPoint, in windows: SystemSettings.Windows) {
        guard windows.dialog == nil, let main = windows.main, main.contains(point) else { return }
        if !SystemSettings.page(in: main).contains(point) { isLost = true }
    }

    mutating func scroll(at point: NSPoint, in windows: SystemSettings.Windows) {
        guard let main = windows.main else { return }
        if SystemSettings.page(in: main).contains(point) { isLost = true }
    }
}
