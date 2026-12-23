import AppKit
import SwiftUI

/// A borderless floating window for the permission guide: its card, or the mark over System Settings. Neither
/// takes focus from Settings. The card closes on Escape and can be dragged when it isn't docked to a target; the
/// mark lets every click through to what it's on.
final class Panel: NSPanel {
    /// Escape was pressed.
    var onCancel: () -> Void = {}
    private let isClickThrough: Bool
    private var docked: NSRect?

    init(hosting view: some View, isClickThrough: Bool = false) {
        self.isClickThrough = isClickThrough
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        let content = NSHostingController(rootView: view)
        content.sizingOptions = isClickThrough ? [] : .intrinsicContentSize
        contentViewController = content
        isFloatingPanel = true
        ignoresMouseEvents = isClickThrough
        level = .statusBar
        backgroundColor = .clear
        isOpaque = false
        hasShadow = !isClickThrough
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    override var canBecomeKey: Bool { !isClickThrough }

    /// What the content wants now. A new window has no size until SwiftUI lays it out, so ask the content.
    var size: NSSize { contentViewController?.view.fittingSize ?? frame.size }

    /// Puts the card under `tip`, or beside `window` when there's nothing to point at or no room,
    /// or in the screen's top corner when there's no room there either, gliding there if it's
    /// already up. Returns where the tip is along the card's top edge.
    func dock(to tip: NSPoint?, beside window: NSRect?) -> CGFloat? {
        let size = size
        let visible = Self.visibleFrame(around: window)
        var origin = NSPoint(x: visible.maxX - size.width, y: visible.maxY - size.height)
        // Too close to the bottom of the screen, the card would cover what it points at, so it goes beside instead.
        let tip = tip.flatMap { $0.y - size.height >= visible.minY ? $0 : nil }
        if let tip {
            origin = NSPoint(x: tip.x - size.width / 2, y: tip.y - size.height)
        } else if let window {
            let right = window.maxX + Theme.Size.margin
            let left = window.minX - Theme.Size.margin - size.width
            if right + size.width <= visible.maxX {
                origin = NSPoint(x: right, y: window.maxY - size.height)
            } else if left >= visible.minX {
                origin = NSPoint(x: left, y: window.maxY - size.height)
            }
        }
        origin.x = min(max(origin.x, visible.minX), visible.maxX - size.width)
        origin.y = min(max(origin.y, visible.minY), visible.maxY - size.height)
        let target = NSRect(origin: origin, size: size)
        isMovableByWindowBackground = tip == nil
        // Only when the place changes, so a card the user dragged stays where they put it.
        if target != docked { move(to: target) }
        let corner = Theme.Radius.panel + Theme.Size.beak
        return tip.map { min(max($0.x - origin.x, corner), size.width - corner) }
    }

    private func move(to target: NSRect) {
        docked = target
        guard isVisible else {
            setFrame(target, display: true)
            alphaValue = 0
            orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = Theme.Motion.appear
                animator().alphaValue = 1
            }
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Theme.Motion.glide
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            animator().setFrame(target, display: true)
        } completionHandler: { [weak self] in
            // The shadow follows the card's outline, and the beak has moved along it.
            MainActor.assumeIsolated { self?.invalidateShadow() }
        }
    }

    /// The usable part of the screen a window is on.
    static func visibleFrame(around window: NSRect?) -> NSRect {
        let center = window.map { NSPoint(x: $0.midX, y: $0.midY) }
        let screen = NSScreen.screens.first { screen in center.map(screen.frame.contains) ?? false } ?? .main
        return (screen?.visibleFrame ?? .zero).insetBy(dx: Theme.Size.margin, dy: Theme.Size.margin)
    }

    override func cancelOperation(_ sender: Any?) { onCancel() }
}
