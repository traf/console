import ConsoleKit
import SwiftUI

/// A live reading. In Glass it's a card, in the same layout as a switch's: its icon on top, then its name and value. In
/// Mono it's a bar that fills up, and in Dot a large number over one. A section's readings sit side by side, one column each.
struct MeterTile: View {
    let meter: Meter
    @Environment(\.look) private var look

    var body: some View {
        Group {
            switch look {
            case .glass: Tile(glyph: .icon(meter.icon), title: meter.title, detail: meter.value) { EmptyView() }
            case .mono: bar
            case .dot: DotMeter(meter: meter)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var bar: some View {
        HStack(spacing: Theme.Space.tight) {
            Name(meter.title)
            Spacer(minLength: 0)
            Text(meter.short).font(Theme.Typeface.value).foregroundStyle(.secondary).textTransition(meter.short)
        }
        .lineLimit(1)
        .padding(.horizontal, Theme.Space.inset)
        .frame(height: Theme.Flat.row)
        .background {
            Rectangle().fill(look.glassOn.fill)
                .scaleEffect(x: min(max(meter.share ?? 0, 0), 1), anchor: .leading)
                .animation(Theme.Motion.reading, value: meter.share)
        }
        .glass(look.glass, in: look.card)
    }
}
