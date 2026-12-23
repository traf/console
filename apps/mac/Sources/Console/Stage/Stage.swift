import AppKit
import ConsoleKit
import Observation

/// Shows a card's live video over the whole panel while its `Video` is open. It grows out of the card, and goes back
/// into it. Opened with the panel closed, such as from Raycast, it comes out of the Mac's camera instead, at the same
/// size.
@MainActor
final class Stage {
    private let video: Video
    private var window: Overlay?
    private var picture: StageView?
    private var keys: Any?
    private var observers: [any NSObjectProtocol] = []

    init(_ video: Video) {
        self.video = video
        Task { [weak self] in
            for await _ in Observations({ [video.isOpen, video.isLive] }) { self?.update() }
        }
    }

    private func update() {
        if video.isOpen, window == nil { open() }
        guard let window, let picture else { return }
        // On its way back it's as good as gone, so clicks go to what's behind it.
        // Left alone until then: once it's set, clear parts of the window catch clicks too.
        if window.ignoresMouseEvents == video.isOpen { window.ignoresMouseEvents = !video.isOpen }
        picture.show(isOpen: video.isOpen, isLive: video.isLive)
    }

    private func open() {
        guard let layer = video.layer, let (home, full, panel) = places() else { return video.end() }
        let screen = NSScreen.screens.first { $0.frame.intersects(full) }?.visibleFrame ?? full
        let room = screen.insetBy(dx: Theme.Size.margin, dy: Theme.Size.margin)
        let shapes = Ratio.allCases.map { ($0, full.covered(by: $0, within: room)) }
        let frame = shapes.reduce(home) { $0.union($1.1) }
        let inside = { (rect: NSRect) in rect.offsetBy(dx: -frame.minX, dy: -frame.minY) }
        let picture = StageView(
            video: layer, size: frame.size, home: inside(home),
            shapes: Dictionary(uniqueKeysWithValues: shapes.map { ($0, inside($1)) }), ratio: video.ratio)
        picture.onResize = { [weak self] in self?.video.ratio = $0 }
        picture.onClick = { [weak self] in self?.video.close() }
        picture.onClosed = { [weak self] in self?.close() }
        let window = Overlay(at: frame)
        window.contentView = picture
        window.becomesKeyOnlyIfNeeded = true
        window.appearance = panel?.appearance
        self.picture = picture
        self.window = window
        watchKeys()
        // A display that's gone sends no more frames, so the way back would never finish and the camera would stay on.
        observe(NSApplication.didChangeScreenParametersNotification) { [weak self] in self?.close() }
        guard let panel else { return window.makeKeyAndOrderFront(nil) }
        // The panel keeps the keyboard, since it closes without it. When it does, this goes with it.
        window.orderFrontRegardless()
        observe(NSWindow.didResignKeyNotification, of: panel) { [weak self] in self?.close() }
    }

    private func close() {
        window?.orderOut(nil)
        window = nil
        picture = nil
        if let keys { NSEvent.removeMonitor(keys) }
        keys = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        video.end()
    }

    /// Where it comes from and how big it gets, on the screen.
    private func places() -> (home: NSRect, full: NSRect, panel: NSWindow?)? {
        if let card = video.card, let panel = card.window, panel.isVisible {
            let home = panel.convertToScreen(card.convert(card.bounds, to: nil))
            return (home.intersection(panel.frame), panel.frame, panel)
        }
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? .main else { return nil }
        let size = NSSize(width: Theme.Size.panel, height: Theme.Size.panelMaxHeight)
        let full = NSRect(
            x: screen.frame.midX - size.width / 2, y: screen.visibleFrame.maxY - Theme.Size.margin - size.height,
            width: size.width, height: size.height)
        let home = NSRect(
            x: screen.frame.midX - Theme.Size.card / 2, y: screen.frame.maxY - Theme.Size.control,
            width: Theme.Size.card, height: Theme.Size.control)
        return (home, full, nil)
    }

    /// Escape closes its dropdown, then it, whether the keyboard is with the panel or here.
    private func watchKeys() {
        keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53, let self, video.isOpen else { return event }
            if picture?.closeDropdown() != true { video.close() }
            return nil
        }
    }

    private func observe(
        _ name: Notification.Name, of object: AnyObject? = nil, then act: @escaping @MainActor @Sendable () -> Void
    ) {
        observers.append(
            NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { _ in
                MainActor.assumeIsolated(act)
            })
    }
}
