import ConsoleKit
import SwiftUI

/// A live reading as a card, in the same layout as a switch's card: its icon on top, then its name and value.
/// A section's readings sit side by side, one column each.
struct MeterTile: View {
    let meter: Meter

    var body: some View {
        Tile(glyph: .icon(meter.icon), title: meter.title, detail: meter.value) { EmptyView() }
            .accessibilityElement(children: .combine)
    }
}
