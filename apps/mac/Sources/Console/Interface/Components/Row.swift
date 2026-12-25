import ConsoleKit
import SwiftUI

/// The one row layout: icon (when there is one), title (over a one-line detail when there is one), and a
/// trailing control or value. Every row is the same height, with or without a detail, and rows sit together on a
/// `RowCard`, like the rows in macOS's own menus and System Settings. In Mono and Dot they're shorter: the detail
/// goes beside the title, and gives way when it's tight.
struct Row<Control: View>: View {
    var glyph: Glyph?
    let title: String
    var detail: String?
    var info: String?
    var isOn = false
    var hovering = false
    /// Without a surface of its own, for one that isn't on a card.
    var isBare = false
    @ViewBuilder var control: Control
    @Environment(\.look) private var look

    var body: some View {
        Group {
            switch look {
            case .glass: glass
            case .mono where !isBare: short.glass(hovering ? look.glassHover : look.glass, in: look.card)
            case .mono, .dot: short.background(hovering ? Theme.Palette.rowHover : .clear)
            }
        }
        .contentShape(Rectangle())
    }

    private var short: some View {
        HStack(spacing: Theme.Space.compact) {
            if let glyph {
                glyph.square(look == .mono ? Theme.Size.glyph : Theme.Size.icon).foregroundStyle(
                    isOn ? .primary : .secondary)
            }
            HStack(spacing: Theme.Space.tight) {
                Name(title)
                if let info { InfoMark(text: info) }
            }
            .layoutPriority(1)
            if let detail {
                Text(detail).font(Theme.Typeface.detail).foregroundStyle(.secondary).textTransition(detail)
            }
            Spacer(minLength: 0)
            control.layoutPriority(1)
        }
        .lineLimit(1)
        .padding(.horizontal, Theme.Space.inset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Theme.Flat.row)
    }

    private var glass: some View {
        HStack(spacing: Theme.Space.compact) {
            if let glyph {
                glyph.square(Theme.Size.icon)
                    .foregroundStyle(isOn ? .primary : .secondary)
            }
            VStack(alignment: .leading, spacing: Theme.Space.lines) {
                HStack(spacing: Theme.Space.tight) {
                    Name(title)
                    if let info { InfoMark(text: info) }
                }
                if let detail {
                    Text(detail).font(Theme.Typeface.detail).foregroundStyle(.secondary)
                        .textTransition(detail)
                }
            }
            .lineLimit(1)
            Spacer(minLength: Theme.Space.compact)
            control
        }
        .frame(minHeight: Theme.Size.row)
        .padding(.horizontal, Theme.Space.inset)
        .padding(.vertical, Theme.Space.compact)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(hovering ? Theme.Palette.rowHover : .clear)
    }
}
