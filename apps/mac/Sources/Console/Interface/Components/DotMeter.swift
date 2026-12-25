import ConsoleKit
import SwiftUI

/// A live reading in Dot: its number in dots, what it counts, and a bar of how full it is.
struct DotMeter: View {
    let meter: Meter
    @Environment(\.look) private var look

    /// "64" of "64/128 GB". Empty while there's nothing to show yet.
    var number: String { String(meter.short.prefix { $0.isNumber || $0 == "." || $0 == "," }) }
    var unit: String { meter.short.dropFirst(number.count).trimmingCharacters(in: .whitespaces) }
    /// "to clean" of "646 MB to clean".
    var rest: String {
        meter.value.hasPrefix(meter.short)
            ? meter.value.dropFirst(meter.short.count).trimmingCharacters(in: .whitespaces) : ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Name(meter.title).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.tight) {
                if !number.isEmpty { Text(number).font(Theme.Typeface.number).textTransition(number) }
                Text(unit).font(Theme.Typeface.detail).foregroundStyle(.secondary).textTransition(unit)
            }
            .frame(height: Theme.Dot.number)
            Spacer(minLength: 0)
            Group {
                if let share = meter.share {
                    bar(share)
                } else {
                    Text(rest).font(Theme.Typeface.detail).foregroundStyle(.secondary)
                }
            }
            .frame(height: Theme.Dot.barHeight)
        }
        .lineLimit(1)
        .padding(Theme.Space.inset)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: look.cardHeight)
        .glass(look.glass, in: look.card)
    }

    private func bar(_ share: Double) -> some View {
        let columns = Theme.Dot.barColumns
        let lit = CGFloat(columns) * min(max(share, 0), 1)
        return DotMatrix(columns: columns, rows: Theme.Dot.barRows).fill(Theme.Dot.off)
            .overlay { DotMatrix(columns: columns, rows: Theme.Dot.barRows, lit: 0...lit).fill(Theme.Palette.on) }
            .animation(Theme.Motion.reading, value: lit)
    }
}
