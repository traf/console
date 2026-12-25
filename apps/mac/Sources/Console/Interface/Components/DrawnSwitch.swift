import SwiftUI

/// The switch of a theme that draws its own: square in Mono, made of dots in Dot. It only shows the state: the whole
/// card or row it's on is the button. What's on takes the tint.
struct DrawnSwitch: View {
    let isOn: Bool
    @Environment(\.look) private var look

    var body: some View {
        if look == .dot { DotSwitch(isOn: isOn) } else { SquareSwitch(isOn: isOn) }
    }
}

private struct SquareSwitch: View {
    let isOn: Bool

    var body: some View {
        Rectangle().fill(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(Theme.Flat.well.fill))
            .frame(width: Theme.Mono.toggle.width, height: Theme.Mono.toggle.height)
            .overlay(alignment: isOn ? .trailing : .leading) {
                Rectangle().fill(isOn ? AnyShapeStyle(Theme.Palette.knob) : AnyShapeStyle(.secondary))
                    .frame(width: Theme.Mono.knob.width, height: Theme.Mono.knob.height)
                    .padding((Theme.Mono.toggle.height - Theme.Mono.knob.height) / 2)
            }
            .animation(Theme.Motion.toggle, value: isOn)
            .accessibilityHidden(true)
    }
}

/// Its round knob moves across a column at a time.
private struct DotSwitch: View {
    let isOn: Bool

    var body: some View {
        dots(isKnob: false).fill(isOn ? AnyShapeStyle(.tint.opacity(Theme.Dot.track)) : AnyShapeStyle(Theme.Dot.off))
            .overlay {
                dots(isKnob: true).fill(isOn ? AnyShapeStyle(Theme.Dot.knob) : AnyShapeStyle(.secondary))
            }
            .frame(width: Theme.Dot.toggle.width, height: Theme.Dot.toggle.height)
            .animation(Theme.Motion.toggle, value: isOn)
            .accessibilityHidden(true)
    }

    private func dots(isKnob: Bool) -> DotMatrix {
        let columns = Theme.Dot.toggleColumns, knob = Theme.Dot.toggleRows
        let start = CGFloat(isOn ? columns - knob : 0)
        return DotMatrix(
            columns: columns, rows: knob, lit: start...start + CGFloat(knob), isRounded: true, isRest: !isKnob)
    }
}
