import AppKit
import ConsoleKit
import Observation

/// Turns the screen the pointer is on white and all the way up, until anything at all happens.
@MainActor
@Observable
final class Flashlight {
    var isOn: Bool { window != nil }
    private var window: LightWindow?
    @ObservationIgnored private let brightness: Brightness
    @ObservationIgnored private var waking = Waking(pointer: .zero)
    @ObservationIgnored private var start: TimeInterval = 0
    @ObservationIgnored private var monitors: [Any?] = []
    @ObservationIgnored private var observers: [(NotificationCenter, any NSObjectProtocol)] = []

    init(brightness: Brightness) { self.brightness = brightness }

    func toggle() { isOn ? turnOff() : turnOn() }

    func turnOff() {
        guard let window else { return }
        self.window = nil
        observers.forEach { $0.removeObserver($1) }
        observers = []
        monitors.compactMap(\.self).forEach(NSEvent.removeMonitor)
        monitors = []
        window.orderOut(nil)
        brightness.restore()
    }

    private func turnOn() {
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? .main else { return }
        // The panel closes without the keyboard, so it keeps it, and is still open afterwards.
        let panel = NSApp.keyWindow
        let window = LightWindow(at: screen.frame, takesKeys: panel == nil)
        self.window = window
        waking = Waking(pointer: pointer)
        start = ProcessInfo.processInfo.systemUptime
        panel == nil ? window.makeKeyAndOrderFront(nil) : window.orderFrontRegardless()
        NSCursor.setHiddenUntilMouseMoves(true)
        if let id = screen.lastingID { brightness.raise(id) }
        watch(for: panel ?? window)
    }

    private func watch(for keyboard: NSWindow) {
        let mouse: NSEvent.EventTypeMask = [
            .mouseMoved, .leftMouseDragged, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel,
        ]
        monitors = [
            // What turns it off does nothing else.
            NSEvent.addLocalMonitorForEvents(matching: mouse.union([.keyDown, .flagsChanged, .gesture, .magnify])) {
                [weak self] in self?.notice($0) == true ? nil : $0
            },
            // What happens on another screen goes to other apps.
            NSEvent.addGlobalMonitorForEvents(matching: mouse) { [weak self] in _ = self?.notice($0) },
        ]
        observe(NSApplication.didChangeScreenParametersNotification, in: .default)
        observe(NSWorkspace.activeSpaceDidChangeNotification, in: NSWorkspace.shared.notificationCenter)
        observe(NSWorkspace.screensDidSleepNotification, in: NSWorkspace.shared.notificationCenter)
        observe(NSWindow.didResignKeyNotification, of: keyboard, in: .default)
    }

    /// True when it turned the light off.
    private func notice(_ event: NSEvent) -> Bool {
        let isRepeat = event.type == .keyDown && event.isARepeat
        guard isOn, !isRepeat, waking.wakes(event.type, at: NSEvent.mouseLocation, after: event.timestamp - start)
        else { return false }
        turnOff()
        return true
    }

    private func observe(_ name: Notification.Name, of object: AnyObject? = nil, in center: NotificationCenter) {
        let observer = center.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.turnOff() }
        }
        observers.append((center, observer))
    }
}

/// White, over everything.
private final class LightWindow: Overlay {
    override init(at frame: NSRect, takesKeys: Bool) {
        super.init(at: frame, takesKeys: takesKeys)
        backgroundColor = .white
        isOpaque = true
        acceptsMouseMovedEvents = true
        setAccessibilityLabel("Flashlight")
        // Movement is otherwise only reported to the app in front.
        contentView?.addTrackingArea(
            NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }
}

/// Tells doing something from the end of the click that turned the light on.
struct Waking {
    /// For this long, only a key counts: a hand leaving the trackpad still moves the pointer.
    static let grace: TimeInterval = 0.4
    /// How far the pointer moves before it's on purpose.
    static let nudge: CGFloat = 4

    /// Where the pointer came to rest.
    private(set) var pointer: CGPoint

    init(pointer: CGPoint) { self.pointer = pointer }

    mutating func wakes(_ event: NSEvent.EventType, at place: CGPoint, after time: TimeInterval) -> Bool {
        if event == .keyDown { return true }
        guard time > Self.grace else {
            pointer = place
            return false
        }
        switch event {
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            return hypot(place.x - pointer.x, place.y - pointer.y) >= Self.nudge
        case .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel, .flagsChanged, .magnify, .rotate, .swipe,
            .smartMagnify:
            return true
        default: return false
        }
    }
}
