import SwiftUI

/// The fade at the panel's bottom. Tall while there's more below, it shrinks to the panel's own padding over the last
/// stretch, so the last row is never dimmed.
enum BottomFade {
    static func height(left: CGFloat) -> CGFloat {
        min(max(Theme.Space.edge + left, Theme.Space.edge), Theme.Size.footer)
    }

    /// How much shows at a share of the way up. Most of it goes close to the edge, so what's fading can still be read, and
    /// it starts without a line.
    static func opacity(at share: Double) -> Double {
        let left = 1 - min(max(share, 0), 1)
        return 1 - left * left
    }

    static let gradient = LinearGradient(
        stops: stride(from: 0, through: 1, by: 0.125).map {
            .init(color: Theme.Palette.mask.opacity(opacity(at: $0)), location: $0)
        }, startPoint: .bottom, endPoint: .top)
}

extension EnvironmentValues {
    @Entry var bottomFade = Theme.Space.edge
}

extension View {
    /// Fades a native control (a switch, a spinner) as it scrolls under the panel's header or out at the bottom.
    /// `PageScroll` fades its page with a gradient mask, but AppKit-backed controls draw in their own layer, which a
    /// SwiftUI mask doesn't reach, so they set their own opacity from where they sit, along the same gradient.
    func edgeFade() -> some View { modifier(EdgeFade()) }
}

private struct EdgeFade: ViewModifier {
    @State private var opacity = 1.0
    @Environment(\.bottomFade) private var bottomFade

    func body(content: Content) -> some View {
        content
            .opacity(opacity)
            .onGeometryChange(for: Double.self) { [bottomFade] proxy in
                guard let viewport = proxy.bounds(of: .scrollView) else { return 1 }
                // Measured from below the header, where the content starts; the fade runs from the panel's top edge.
                let y = proxy.frame(in: .scrollView).midY
                let top = (y + Theme.Size.header) / Theme.Size.header
                let bottom = BottomFade.opacity(at: (viewport.height - y) / bottomFade)
                return min(1, max(0, min(top, bottom)))
            } action: {
                opacity = $0
            }
    }
}
