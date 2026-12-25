import SwiftUI

extension View {
    /// Nothing inside moves while it's scrolled out of sight or its page isn't showing: what's new is there at once.
    /// macOS draws each frame of rolling text on the main thread, seen or not, so it would slow down what is in sight.
    func stillOutOfSight() -> some View { modifier(StillOutOfSight()) }
}

private struct StillOutOfSight: ViewModifier {
    @State private var isInSight = true
    @Environment(\.isPageShowing) private var isPageShowing

    func body(content: Content) -> some View {
        // SwiftUI only follows what's read here, not in the closure.
        let isStill = !isInSight || !isPageShowing
        content
            .transaction {
                guard isStill else { return }
                $0.animation = nil
                $0.disablesAnimations = true
            }
            // It still moves with its section, such as when another is dragged past it.
            .geometryGroup()
            .onGeometryChange(for: Bool.self) { proxy in
                guard let viewport = proxy.bounds(of: .scrollView) else { return true }
                // Measured from below the header, and what's under the header still shows.
                let frame = proxy.frame(in: .scrollView)
                return frame.maxY > -Theme.Size.header && frame.minY < viewport.height
            } action: {
                isInSight = $0
            }
    }
}
