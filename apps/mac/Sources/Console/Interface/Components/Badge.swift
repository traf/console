import SwiftUI

/// A capsule of glass holding a short label: a shortcut, a step number, a status.
struct Badge<Content: View>: View {
    /// A fixed width, to line up with a neighbour such as a switch; otherwise the badge fits its label.
    var width: CGFloat?
    var glass = Theme.Palette.glass
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: Theme.Space.tight) { content }
            .font(Theme.Typeface.label)
            .foregroundStyle(.secondary)
            .padding(.horizontal, width == nil ? Theme.Space.compact : 0)
            .frame(width: width, height: Theme.Size.chip)
            .glass(glass, in: Capsule())
    }
}
