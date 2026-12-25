import ConsoleKit
import SwiftUI

extension Ratio: DropdownChoice {
    var name: String { rawValue }
}

/// Picks the shape live video opens in, from its card. As wide for every choice, so nothing moves.
struct RatioDropdown: View {
    @Bindable var video: Video
    @State private var isOpen = false
    @Environment(\.look) private var look
    @State private var hovering = false

    var body: some View {
        Button {
            isOpen.toggle()
        } label: {
            Badge(
                width: Theme.Size.ratio, glass: hovering || isOpen ? look.glassOn : look.glass
            ) {
                RatioLabel(ratio: video.ratio)
            }
            .contentShape(look.chip)
        }
        .buttonStyle(Press())
        .pointerStyle(.link)
        .onHover { hovering = $0 }
        .animation(Theme.Motion.hover, value: hovering)
        .dropdown("Aspect ratio", choice: $video.ratio, isOpen: $isOpen) { RatioMark(ratio: $0) }
    }
}

/// The shape picked, and that it can be changed.
struct RatioLabel: View {
    let ratio: Ratio

    var body: some View {
        HStack(spacing: Theme.Space.tight) {
            Text(ratio.name).font(Theme.Typeface.label).textTransition(ratio.name)
            // The artwork is a third of its square, so its empty sides don't count as space.
            Icon.chevronGrabber.square(Theme.Size.mark).padding(.horizontal, -Theme.Space.tight)
        }
    }
}

/// A picture of the shape.
struct RatioMark: View {
    let ratio: Ratio

    var body: some View {
        Theme.Shape.mark.strokeBorder(lineWidth: Theme.Size.line)
            .aspectRatio(ratio.value ?? Theme.Size.panel / Theme.Size.panelMaxHeight, contentMode: .fit)
            .square(Theme.Size.mark)
    }
}
