import SwiftUI

/// A tilted band of light crossing a surface; `position` runs from `start`, off the leading edge, to `end`, off the
/// trailing edge, in its widths.
struct Sheen: View {
    let position: CGFloat
    /// Far enough off each side that the tilted band is fully outside at rest.
    static let start: CGFloat = -1.2
    static let end: CGFloat = 1.4

    var body: some View {
        GeometryReader { proxy in
            // A soft band, taller than the surface so its tilted ends never show, swept left to right.
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0), .init(color: Theme.Palette.sheen, location: 0.5),
                    .init(color: .clear, location: 1),
                ], startPoint: .leading, endPoint: .trailing
            )
            .frame(
                width: proxy.size.width * Theme.Motion.sheenWidth, height: proxy.size.height * Theme.Motion.sheenHeight
            )
            .rotationEffect(.degrees(Theme.Motion.sheenAngle))
            .offset(x: position * proxy.size.width, y: -proxy.size.height)
        }
        .allowsHitTesting(false)
    }
}

/// The sheen passing over and over while something is under way. Still for people who prefer less motion.
struct Shimmer: View {
    @State private var position = Sheen.start
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Sheen(position: position).onAppear {
            guard !reduceMotion else { return }
            withAnimation(Theme.Motion.shimmer) { position = Sheen.end }
        }
    }
}
