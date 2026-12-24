import AppKit
import ConsoleKit
import Observation

/// Shows the page behind a row in a small window beside the panel, the way Quick Look does. One at a time, and gone
/// with the panel.
@MainActor @Observable
final class Peeking {
    /// The row it belongs to. It keeps showing on its way out.
    private(set) var entry: Ranking.Entry?
    private(set) var isOpen = false
    /// Looks a row up by its ID, so the window follows it as it changes.
    @ObservationIgnored var find: (String) -> Ranking.Entry? = { _ in nil }
    /// The row on the panel, which it grows toward.
    @ObservationIgnored private weak var row: NSView?
    @ObservationIgnored private var window: Overlay?
    @ObservationIgnored private var card: PeekCard?
    @ObservationIgnored private var keys: Any?
    @ObservationIgnored private var panelClosed: (any NSObjectProtocol)?

    func isShowing(_ id: String) -> Bool { isOpen && entry?.id == id }

    /// A second click on the same row puts it away. One on another row shows that one's instead, in the same window.
    func toggle(_ next: Ranking.Entry, from row: NSView?) {
        if isShowing(next.id) { return close() }
        guard next.peek != nil, let row, let panel = row.window, panel.isVisible else { return }
        self.row = row
        entry = next
        isOpen = true
        if window == nil { open(over: panel) }
        card?.show(isOpen: true, anchor: anchor)
    }

    func close() {
        guard isOpen else { return }
        isOpen = false
        card?.show(isOpen: false, anchor: anchor)
    }

    /// At once, such as when the panel closes.
    func end() {
        isOpen = false
        card?.stop()
        window?.orderOut(nil)
        // Lets go of the page, and with it of its server.
        window?.contentView = nil
        window = nil
        card = nil
        entry = nil
        if let keys { NSEvent.removeMonitor(keys) }
        keys = nil
        if let panelClosed { NotificationCenter.default.removeObserver(panelClosed) }
        panelClosed = nil
    }

    private func open(over panel: NSWindow) {
        let frame = Self.frame(beside: panel.frame, within: Panel.visibleFrame(around: panel.frame))
        let window = Overlay(at: frame, takesKeys: false)
        let content = FloatingHost(rootView: PeekView(peeking: self))
        // It's given its size, and never asks for one.
        content.sizingOptions = []
        self.window = window
        let card = PeekCard(content, size: frame.size)
        card.onClosed = { [weak self] in self?.end() }
        self.card = card
        window.contentView = card
        window.hasShadow = true
        window.appearance = panel.appearance
        window.alphaValue = 0
        window.orderFrontRegardless()
        // Escape puts it away before the panel.
        keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53, let self, isOpen else { return event }
            close()
            return nil
        }
        panelClosed = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: panel, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.end() } }
    }

    // MARK: - Where it goes

    /// The point of the window nearest its row, on the edge facing it. Nil once the row is gone.
    private var anchor: CGPoint? {
        guard let row, let panel = row.window, let window else { return nil }
        let place = panel.convertToScreen(row.convert(row.bounds, to: nil)), frame = window.frame
        return CGPoint(
            x: place.midX > frame.midX ? frame.width : 0, y: min(max(place.midY - frame.minY, 0), frame.height))
    }

    /// Beside the panel with their tops level, so its buttons are always on the screen. On the left, unless there's only
    /// room on the right.
    static func frame(beside panel: NSRect, within screen: NSRect) -> NSRect {
        let size = PeekView.size
        let left = panel.minX - Theme.Size.margin - size.width, right = panel.maxX + Theme.Size.margin
        let x = left >= screen.minX ? left : right + size.width <= screen.maxX ? right : screen.minX
        return NSRect(x: x, y: panel.maxY - size.height, width: size.width, height: size.height)
    }
}
