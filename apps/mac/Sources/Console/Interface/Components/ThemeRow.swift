import SwiftUI

/// Picks the panel's theme, each shown as a tiny card or grid of its own.
struct ThemeRow: View {
    @AppStorage(Look.key) private var choice = Look.glass

    var body: some View {
        DropdownRow(title: "Theme", choice: $choice) { LookMark(look: $0) }
    }
}

struct LookMark: View {
    let look: Look

    var body: some View {
        Group {
            switch look {
            case .glass: Theme.Shape.swatch.strokeBorder(lineWidth: Theme.Size.line)
            case .mono: Theme.Shape.square.strokeBorder(lineWidth: Theme.Size.line)
            case .dot: DotMatrix(columns: Theme.Dot.swatch, rows: Theme.Dot.swatch)
            }
        }
        .square(Theme.Size.mark)
    }
}
