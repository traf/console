import ConsoleKit
import SwiftUI

/// What's on top of live video: its shape, in the same dropdown as on its card, and closing.
struct StageControls: View {
    @MainActor @Observable
    final class State {
        var ratio: Ratio
        var isPicking = false
        @ObservationIgnored var pick: (Ratio) -> Void = { _ in }

        init(ratio: Ratio) { self.ratio = ratio }
    }

    @Bindable var state: State

    /// Where the dropdown's button is in a picture of this size, from its bottom left.
    static func button(in frame: CGRect) -> CGRect {
        CGRect(
            x: frame.maxX - Theme.Space.edge - Theme.Size.control - Theme.Space.cluster - Theme.Size.ratio,
            y: frame.maxY - Theme.Space.edge - Theme.Size.control, width: Theme.Size.ratio, height: Theme.Size.control)
    }

    var body: some View {
        HStack(spacing: Theme.Space.cluster) {
            GlassButton(label: "Aspect ratio") {
                state.isPicking.toggle()
            } content: {
                RatioLabel(ratio: state.ratio).frame(width: Theme.Size.ratio, height: Theme.Size.control)
            }
            .dropdown(
                "Aspect ratio", choice: Binding(get: { state.ratio }, set: { state.pick($0) }),
                isOpen: $state.isPicking
            ) { RatioMark(ratio: $0) }
            // Only shows that it closes. The click is the picture's, since anywhere will do.
            IconButton(icon: .crossMedium, label: "Close") {}
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        .dropdowns()
        .pickedLook()
        .padding(Theme.Space.edge)
        .background {
            if state.isPicking {
                Color.clear.contentShape(Rectangle()).onTapGesture { state.isPicking = false }
            }
        }
    }
}

/// Takes clicks without its window having the keyboard. The panel keeps it, since it closes when it doesn't.
final class StageControlsView: NSHostingView<StageControls> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var needsPanelToBecomeKey: Bool { false }
}
