import SwiftUI

/// A view found by `Place`, for as long as it's there.
final class Spot {
    weak var view: NSView?
}

/// Hands over the view something is drawn in, for what needs to know where that is on the screen, such as live video
/// growing out of its card.
struct Place: NSViewRepresentable {
    let found: (NSView) -> Void

    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ view: NSView, context: Context) { found(view) }
}
