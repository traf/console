import SwiftUI

/// Picks the color of switches, each shown on a tiny one. The first choice follows macOS.
struct ToggleColorRow: View {
    @AppStorage(ToggleColor.key) private var choice = ToggleColor.automatic

    var body: some View {
        DropdownRow(title: "Toggle color", choice: $choice) { SwitchMark(choice: $0) }
    }
}

/// A switch that's on, as the theme has it. Glass gets a picture, since macOS's own doesn't come this small.
private struct SwitchMark: View {
    let choice: ToggleColor
    @Environment(\.look) private var look

    var body: some View {
        if look == .glass { picture } else { DrawnSwitch(isOn: true).tint(fill) }
    }

    private var picture: some View {
        Theme.Shape.pill(Theme.Size.switchMark.height).fill(fill)
            .frame(width: Theme.Size.switchMark.width, height: Theme.Size.switchMark.height)
            .overlay(alignment: .trailing) {
                Theme.Shape.pill(Theme.Size.switchKnob.height).fill(Theme.Palette.knob)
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
