import SwiftUI

/// Views in an `Overlay` that take clicks without its window having the keyboard. The panel keeps it, since it closes
/// when it doesn't.
final class FloatingHost<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var needsPanelToBecomeKey: Bool { false }
}
