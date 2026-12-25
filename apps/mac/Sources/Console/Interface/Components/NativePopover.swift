import AppKit
import SwiftUI
import WebKit

/// SwiftUI's own `popover` closes itself on any click and can take focus, which would close the panel. This one never
/// does. It goes under what it's behind, or with `close`, beside the whole panel and level with it.
struct NativePopover<Content: View>: NSViewRepresentable {
    let isShown: Bool
    /// For one that stays up until it's closed. Escape does too.
    var close: (() -> Void)?
    let content: () -> Content

    @MainActor
    final class Coordinator: NSObject, NSPopoverDelegate {
        private(set) var popover: NSPopover?
        private var events: Any?

        /// A new one each time, since the last can still be fading out.
        func open(_ content: NSViewController) -> NSPopover {
            let popover = NSPopover()
            popover.behavior = .applicationDefined
            popover.delegate = self
            popover.contentViewController = content
            self.popover = popover
            return popover
        }

        /// Closes it on Escape, and keeps clicks and typing from a page in it, so nothing there is set off by accident. Scrolling
        /// is left alone.
        func watch(_ close: @escaping () -> Void) {
            events = NSEvent.addLocalMonitorForEvents(
                matching: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]
            ) { [weak self] event in
                guard let window = self?.popover?.contentViewController?.view.window else { return event }
                if event.type == .keyDown {
                    guard event.keyCode == 53 else { return event.window == window ? nil : event }
                    close()
                    return nil
                }
                guard event.window == window else { return event }
                let views = sequence(first: window.contentView?.hitTest(event.locationInWindow)) { $0?.superview }
                return views.prefix { $0 != nil }.contains { $0 is WKWebView } ? nil : event
            }
        }

        func close() {
            if let events { NSEvent.removeMonitor(events) }
            events = nil
            popover?.close()
            popover = nil
        }

        /// Lets go of what was shown once it's out of sight, so a page stops running.
        func popoverDidClose(_ notification: Notification) {
            (notification.object as? NSPopover)?.contentViewController = nil
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        guard isShown, let panel = view.window?.contentView else { return context.coordinator.close() }
        guard context.coordinator.popover == nil else { return }
        let host = NSHostingController(rootView: content())
        host.sizingOptions = .preferredContentSize
        let popover = context.coordinator.open(host)
        if let close {
            let row = view.convert(view.bounds, to: panel)
            let place = NSRect(x: panel.bounds.minX, y: row.minY, width: panel.bounds.width, height: row.height)
            popover.hasFullSizeContent = true
            // Colors as they are on the panel. A popover's own would mix with what's behind it.
            host.view.appearance = view.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
                .flatMap(NSAppearance.init(named:))
            popover.show(relativeTo: place, of: panel, preferredEdge: .minX)
            context.coordinator.watch(close)
        } else {
            popover.show(relativeTo: view.bounds, of: view, preferredEdge: .maxY)
            host.view.window?.ignoresMouseEvents = true
        }
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) { coordinator.close() }
}
