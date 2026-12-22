import AppKit
import ConsoleKit
import Observation
import SwiftUI

/// Shows the user the switch to turn on for a permission. A card docks under it in System Settings, its beak
/// pointing at a ring drawn over it, and closes by itself once access is granted.
///
/// It needs no permission of its own: window frames and mouse clicks are readable by any app, and what's inside
/// Settings is known from its layout (`SystemSettings`). Where that isn't certain, it doesn't point.
///
/// The main panel and the guide take turns: the panel closes when the guide opens, and the guide closes when the
/// panel opens.
@MainActor
@Observable
final class Guide: PermissionPresenter {
    /// Updated many times a second, so the card watches `isAway` instead, which changes only when it should.
    @ObservationIgnored private var walkthrough = Walkthrough() {
        didSet { if isAway != walkthrough.isAway { isAway = walkthrough.isAway } }
    }
    private(set) var isAway = false
    private(set) var permission: Permission?
    /// Where the card's beak points, from its leading edge, or nil when there's nothing to point at.
    private(set) var beak: CGFloat?
    /// Whether the exact thing to click is marked, so the card can say so.
    private(set) var isMarked = false

    /// Closes the main panel, set by `Root` while it's open. SwiftUI's own dismissal, because closing the window
    /// directly leaves the menu bar icon highlighted.
    @ObservationIgnored var closePanel: () -> Void = {}
    @ObservationIgnored private var card: Panel?
    @ObservationIgnored private var pointer: Panel?
    @ObservationIgnored private var shown: Target?
    @ObservationIgnored private var following: Task<Void, Never>?
    @ObservationIgnored private var clicks: Any?

    func present(_ permission: Permission) {
        close()
        closePanel()
        self.permission = permission
        start()
    }

    /// Leaves the guide alone when it has moved on to another permission.
    func dismiss(_ permission: Permission) {
        if permission.name == self.permission?.name { close() }
    }

    /// Opens Settings on the right page and points from there. Start over does it again.
    func start() {
        guard let permission else { return }
        following?.cancel()
        point(at: nil)
        walkthrough = Walkthrough()
        following = Task { [weak self] in
            await SystemSettings.open(permission)
            guard !Task.isCancelled else { return }
            // Clicks while it opened don't count, and neither does the time it took.
            self?.walkthrough = Walkthrough()
            self?.watchClicks()
            await self?.follow()
        }
    }

    /// Closes the guide, or stops it from opening. Access is still awaited; the card's notice reopens it.
    func close() {
        following?.cancel()
        following = nil
        if let clicks { NSEvent.removeMonitor(clicks) }
        clicks = nil
        card?.close()
        card = nil
        pointer?.close()
        pointer = nil
        shown = nil
        permission = nil
    }

    // MARK: - Following along

    /// Keeps the card and its mark on the current target, and notices Settings come and go.
    private func follow() async {
        let card = card ?? Panel(hosting: PermissionGuide(guide: self) { [weak self] in self?.close() })
        card.onCancel = { [weak self] in self?.close() }
        self.card = card
        while !Task.isCancelled {
            let windows = SystemSettings.windows()
            walkthrough.see(windows)
            let target = target(in: windows)
            let tip = card.dock(to: target?.tip, beside: windows.main)
            if beak != tip { beak = tip }
            if isMarked != (target?.isMarked == true) { isMarked.toggle() }
            // Marks would float over other apps, so they show only while Settings is in front.
            point(at: SystemSettings.isFrontmost ? target : nil)
            // Slower while Settings isn't on screen: there's nothing to follow.
            try? await Task.sleep(for: .milliseconds(walkthrough.isAway ? 500 : 50))
        }
    }

    /// What to mark, and the point under it for the card's beak.
    private struct Target: Equatable {
        let frame: NSRect
        /// False when only the window is known; the beak still points at it.
        var isMarked = true
        /// Where along it to point, when not the middle.
        var x: CGFloat?
        var tip: NSPoint { NSPoint(x: x ?? frame.midX, y: frame.minY - Theme.Size.drop) }
    }

    /// The window that asks to confirm, or Console's row, pointing at its switch. When the page doesn't land on the
    /// row, the card shows what to look for instead: a mark across every app's switch would mislead.
    private func target(in windows: SystemSettings.Windows) -> Target? {
        if let dialog = windows.dialog { return Target(frame: dialog, isMarked: false) }
        guard !walkthrough.isLost, permission?.granting == .switching(landsOnApp: true), let main = windows.main
        else { return nil }
        return SystemSettings.switchRow(in: main).map { Target(frame: $0, x: SystemSettings.switchCenter(in: main)) }
    }

    private func point(at target: Target?) {
        guard target != shown else { return }
        shown = target
        guard let target, target.isMarked else {
            pointer?.close()
            pointer = nil
            return
        }
        if pointer == nil { pointer = Panel(hosting: Pointer(), isClickThrough: true) }
        pointer?.setFrame(target.frame, display: true)
        pointer?.orderFrontRegardless()
    }

    /// Clicks and scrolls in Settings, which any app can hear about without permission.
    private func watchClicks() {
        guard clicks == nil else { return }
        clicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp, .scrollWheel]) { [weak self] event in
            let isClick = event.type == .leftMouseUp
            guard isClick || event.scrollingDeltaY != 0 else { return }
            MainActor.assumeIsolated {
                guard let self, SystemSettings.isFrontmost else { return }
                let windows = SystemSettings.windows()
                let point = NSEvent.mouseLocation
                if isClick {
                    self.walkthrough.click(at: point, in: windows)
                } else {
                    self.walkthrough.scroll(at: point, in: windows)
                }
            }
        }
    }
}
