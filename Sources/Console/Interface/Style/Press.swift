import SwiftUI

/// Every button in the panel: the pointing-hand cursor while it can be clicked, and an answer on press so every
/// click shows before the state changes. Cards and controls sink slightly; rows (`Press(.row)`), which run to
/// their card's edges, darken a step instead, since shrinking them would show the card's edge around them.
struct Press: ButtonStyle {
    enum Kind { case control, row }

    var kind = Kind.control
    @Environment(\.isEnabled) private var isEnabled

    init(_ kind: Kind = .control) { self.kind = kind }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(kind == .control && configuration.isPressed ? Theme.Motion.pressScale : 1)
            .background(kind == .row && configuration.isPressed ? Theme.Palette.rowHover : .clear)
            .animation(Theme.Motion.press, value: configuration.isPressed)
            .pointerStyle(isEnabled ? .link : nil)
    }
}
