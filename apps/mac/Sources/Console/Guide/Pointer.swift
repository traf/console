import SwiftUI

/// The ring over System Settings that the card's beak points at, gently pulsing.
struct Pointer: View {
    @State private var isPulsing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Theme.Shape.inset.fill(Theme.Palette.mark)
            .strokeBorder(Theme.Palette.on, lineWidth: Theme.Size.ring)
            .opacity(isPulsing ? Theme.Motion.pulseOpacity : 1)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(Theme.Motion.pulse) { isPulsing = true }
            }
            .accessibilityHidden(true)
    }
}
