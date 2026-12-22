import ConsoleKit
import SwiftUI

/// The one card layout for the grid: icon and a trailing control on top, title and a one-line detail below, on
/// glass. Every card is the same height.
struct Tile<Control: View>: View {
    let glyph: Glyph
    let title: String
    let detail: String
    var isOn = false
    var hovering = false
    @ViewBuilder var control: Control

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                glyph.frame(width: Theme.Size.icon, height: Theme.Size.icon).foregroundStyle(
                    isOn ? .primary : .secondary)
                Spacer()
                control
            }
            .frame(height: Theme.Size.icon)
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: Theme.Space.lines) {
                Text(title).font(Theme.Typeface.title).foregroundStyle(.primary).textTransition(title)
                Text(detail).font(Theme.Typeface.detail).foregroundStyle(.secondary)
                    .textTransition(detail)
            }
            .lineLimit(1)
        }
        .padding(Theme.Space.inset)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: Theme.Size.card)
        .glass(
            isOn ? Theme.Palette.glassOn : hovering ? Theme.Palette.glassHover : Theme.Palette.glass,
            in: Theme.Shape.inset
        )
        .contentShape(Theme.Shape.inset)
    }
}
