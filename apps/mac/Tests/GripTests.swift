import AppKit
import Testing

@testable import Console

/// The handle sections are dragged by, in a window that's never shown.
@MainActor
struct GripTests {
    private let grip = GripView(frame: NSRect(x: 0, y: 0, width: 28, height: 28))
    private let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: .borderless, backing: .buffered,
        defer: true)

    init() {
        window.isReleasedWhenClosed = false
        window.contentView?.addSubview(grip)
    }

    private func event(_ type: NSEvent.EventType, y: CGFloat) -> NSEvent {
        NSEvent.mouseEvent(
            with: type, location: NSPoint(x: 10, y: y), modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    @Test func dragsFromWhereItWasGrabbed() {
        var drags: [[CGFloat]] = [], drops = 0
        grip.onDrag = { drags.append([$0, $1]) }
        grip.onDrop = { drops += 1 }
        grip.mouseDown(with: event(.leftMouseDown, y: 20))
        grip.mouseDragged(with: event(.leftMouseDragged, y: 19))
        #expect(drags.isEmpty)
        grip.mouseDragged(with: event(.leftMouseDragged, y: 10))
        grip.mouseUp(with: event(.leftMouseUp, y: 10))
        #expect(drags == [[80, 90]])
        #expect(drops == 1)
    }

    @Test func aClickMovesNothing() {
        var changes = 0
        grip.onDrag = { _, _ in changes += 1 }
        grip.onDrop = { changes += 1 }
        grip.mouseDown(with: event(.leftMouseDown, y: 20))
        grip.mouseUp(with: event(.leftMouseUp, y: 20))
        #expect(changes == 0)
    }

    @Test func menuOffersOnlyMovesThatWork() {
        grip.canMove = { $0 > 0 }
        let items = grip.menu(for: event(.rightMouseDown, y: 20))?.items ?? []
        #expect(items.map(\.title) == ["Move up", "Move down"])
        #expect(items.map(\.isEnabled) == [false, true])
    }
}
