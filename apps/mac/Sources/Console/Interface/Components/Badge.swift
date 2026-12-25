import SwiftUI

/// A capsule of glass, or a square in Mono, holding a short label: a shortcut, a step number, a status.
struct Badge<Content: View>: View {
    /// A fixed width, to line up with a neighbour such as a switch; otherwise the badge fits its label.
    var width: CGFloat?
    /// The theme's own unless set.
    var glass: Theme.Glass?
    @ViewBuilder var content: Content
    @Environment(\.look) private var look

    var body: some View {
        HStack(spacing: Theme.Space.tight) { content }
            .font(Theme.Typeface.label)
            .foregroundStyle(.secondary)
            .padding(.horizontal, width == nil ? Theme.Space.compact : 0)
            .frame(width: width, height: Theme.Size.chip)
            .glass(glass ?? look.glass, in: look.chip)
    }
}
