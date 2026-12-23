import SwiftUI

/// Picks the color of switches, each shown on a tiny one. The first choice follows macOS.
struct ToggleColorRow: View {
    @AppStorage(ToggleColor.key) private var choice = ToggleColor.automatic

    var body: some View {
        DropdownRow(title: "Toggle color", choice: $choice) { SwitchMark(choice: $0) }
    }
}

/// A picture of a switch that's on, in the native one's proportions, which doesn't come this small.
private struct SwitchMark: View {
    let choice: ToggleColor

    var body: some View {
        Capsule().fill(fill)
            .frame(width: Theme.Size.switchMark.width, height: Theme.Size.switchMark.height)
            .overlay(alignment: .trailing) {
                Capsule().fill(Theme.Palette.knob)
                    .frame(width: Theme.Size.switchKnob.width, height: Theme.Size.switchKnob.height)
                    .padding(.trailing, (Theme.Size.switchMark.height - Theme.Size.switchKnob.height) / 2)
            }
    }

    /// Every color for the one that can be any of them, like Multicolor in System Settings. The wheel turns around the
    /// middle of what the knob leaves in sight.
    private var fill: AnyShapeStyle {
        guard choice == .automatic else { return AnyShapeStyle(choice.color) }
        let wheel: [ToggleColor] = [.orange, .red, .pink, .purple, .blue, .green, .yellow, .orange]
        let sight = Theme.Size.switchMark.width - Theme.Size.switchKnob.width
        return AnyShapeStyle(
            AngularGradient(
                colors: wheel.map(\.color), center: UnitPoint(x: sight / 2 / Theme.Size.switchMark.width, y: 0.5),
                angle: .degrees(-90)))
    }
}
