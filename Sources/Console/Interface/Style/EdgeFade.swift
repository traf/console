import SwiftUI

extension View {
    /// Fades a native control (a switch, a spinner) as it scrolls under the panel's header or out at the bottom.
    /// `Root` fades its pages with a gradient mask, but AppKit-backed controls draw in their own layer, which a
    /// SwiftUI mask doesn't reach, so they set their own opacity from where they sit, along the same gradient.
    func edgeFade() -> some View { modifier(EdgeFade()) }
}

private struct EdgeFade: ViewModifier {
    @State private var opacity = 1.0

    func body(content: Content) -> some View {
        content
            .opacity(opacity)
            .onGeometryChange(for: Double.self) { proxy in
                guard let viewport = proxy.bounds(of: .scrollView) else { return 1 }
                // Measured from below the header, where the content starts; the fade runs from the panel's top edge.
                let y = proxy.frame(in: .scrollView).midY
                let top = (y + Theme.Size.header) / Theme.Size.header
                let bottom = (viewport.height - y) / Theme.Space.edge
                return min(1, max(0, min(top, bottom)))
            } action: {
                opacity = $0
            }
    }
}
