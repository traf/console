import AppKit
import ConsoleKit
import SwiftUI

/// Drags a section to another place. Right-clicking it moves the section without dragging.
struct DragHandle: View {
    let name: String
    let sections: Sections
    @State private var hovering = false

    var body: some View {
        Icon.dragHandle.square(Theme.Size.mark)
            .foregroundStyle(hovering || sections.lifted?.name == name ? .secondary : .tertiary)
            .animation(Theme.Motion.hover, value: hovering)
            .allowsHitTesting(false)
            // Room around the icon to grab it by, without making the heading taller.
            .overlay { Grip(name: name, sections: sections, hovering: $hovering).padding(-Theme.Space.compact) }
    }
}

extension View {
    /// The same for VoiceOver.
    func moveActions(_ name: String, in sections: Sections?) -> some View {
        accessibilityActions {
            if let sections, sections.canMove(name, by: -1) { Button("Move up") { sections.move(name, by: -1) } }
            if let sections, sections.canMove(name, by: 1) { Button("Move down") { sections.move(name, by: 1) } }
        }
    }
}

/// The part that takes the pointer. It's a view of macOS's own because SwiftUI's hand goes back to the arrow
/// whenever the panel redraws, and so do macOS's cursor rects. Setting it on every move is what holds.
private struct Grip: NSViewRepresentable {
    let name: String
    let sections: Sections
    @Binding var hovering: Bool

    func makeNSView(context: Context) -> GripView { GripView() }

    func updateNSView(_ view: GripView, context: Context) {
        view.onHover = { hovering = $0 }
        view.onDrag = { sections.drag(name, from: $0, to: $1) }
        view.onDrop = { sections.drop() }
        view.canMove = { sections.canMove(name, by: $0) }
        view.onMove = { sections.move(name, by: $0) }
    }
}

final class GripView: NSView {
    var onHover: (Bool) -> Void = { _ in }
    /// From where the drag started to where it is, both down from the panel's top.
    var onDrag: (CGFloat, CGFloat) -> Void = { _, _ in }
    var onDrop: () -> Void = {}
    var canMove: (Int) -> Bool = { _ in false }
    var onMove: (Int) -> Void = { _ in }
    private var start: CGFloat?
    private var isDragging = false

    // MARK: Cursor

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(
            NSTrackingArea(
                rect: .zero,
                options: [.cursorUpdate, .mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                owner: self))
    }

    override func cursorUpdate(with event: NSEvent) { cursor.set() }
    override func mouseMoved(with event: NSEvent) { cursor.set() }

    override func mouseEntered(with event: NSEvent) {
        cursor.set()
        onHover(true)
    }

    override func mouseExited(with event: NSEvent) {
        // A drag can leave it for a moment.
        if start == nil { NSCursor.arrow.set() }
        onHover(false)
    }

    private var cursor: NSCursor { start == nil ? .openHand : .closedHand }

    private func grab(at place: CGFloat?) {
        start = place
        cursor.set()
    }

    // MARK: Dragging

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        // The panel can close before a drag ends.
        isDragging = false
        grab(at: place(of: event))
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start else { return }
        let now = place(of: event)
        guard isDragging || abs(now - start) >= Theme.Space.lines else { return }
        isDragging = true
        onDrag(start, now)
    }

    override func mouseUp(with event: NSEvent) {
        if isDragging { onDrop() }
        isDragging = false
        grab(at: nil)
    }

    private func place(of event: NSEvent) -> CGFloat {
        (window?.contentView?.bounds.height ?? 0) - event.locationInWindow.y
    }

    // MARK: Menu

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for (title, places) in [("Move up", -1), ("Move down", 1)] {
            let item = NSMenuItem(title: title, action: #selector(move), keyEquivalent: "")
            item.target = self
            item.tag = places
            item.isEnabled = canMove(places)
            menu.addItem(item)
        }
        return menu
    }

    @objc private func move(_ item: NSMenuItem) { onMove(item.tag) }
}
