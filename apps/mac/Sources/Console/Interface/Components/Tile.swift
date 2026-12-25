import ConsoleKit
import SwiftUI

/// The one card layout for the grid: icon and a trailing control on top, title and a one-line detail below. Every card is
/// the same height, which the theme sets.
struct Tile<Control: View>: View {
    let glyph: Glyph
    let title: String
    let detail: String
    var isOn = false
    var hovering = false
    @ViewBuilder var control: Control
    @Environment(\.look) private var look

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                glyph.square(look.cardIcon).foregroundStyle(isOn ? .primary : .secondary)
                Spacer()
                control
            }
            .frame(height: look.cardIcon)
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: Theme.Space.lines) {
                Name(title)
                Text(detail).font(look == .mono ? Theme.Typeface.sublabel : Theme.Typeface.detail)
                    .foregroundStyle(.secondary)
                    .textTransition(detail)
            }
        }
        .lineLimit(1)
        .padding(Theme.Space.inset)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: look.cardHeight)
        .glass(isOn ? look.glassOn : hovering ? look.glassHover : look.glass, in: look.card)
        .contentShape(look.card)
    }
}
