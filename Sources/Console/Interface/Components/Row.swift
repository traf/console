import ConsoleKit
import SwiftUI

/// The one row layout: icon (when there is one), title (over a one-line detail when there is one), and a
/// trailing control or value. Every row is the same height, with or without a detail, and rows sit together on a `RowCard`, like
/// the rows in macOS's own menus and System Settings.
struct Row<Control: View>: View {
    var glyph: Glyph?
    let title: String
    var detail: String?
    var info: String?
    /// The part of the title to stand out, such as a name; the rest of the title is quieter.
    var emphasis: String?
    var isOn = false
    var hovering = false
    @ViewBuilder var control: Control

    var body: some View {
        HStack(spacing: Theme.Space.compact) {
            if let glyph {
                glyph.frame(width: Theme.Size.icon, height: Theme.Size.icon)
                    .foregroundStyle(isOn ? .primary : .secondary)
            }
            VStack(alignment: .leading, spacing: Theme.Space.lines) {
                HStack(spacing: Theme.Space.tight) {
                    titleText.font(Theme.Typeface.title).textTransition(title)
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
        .contentShape(Rectangle())
    }

    private var titleText: Text {
        guard let emphasis, let range = title.range(of: emphasis) else { return Text(title).foregroundStyle(.primary) }
        return Text(
            "\(Text(title[..<range.lowerBound]).foregroundStyle(Theme.Palette.lighter))\(Text(emphasis).foregroundStyle(.primary))\(Text(title[range.upperBound...]).foregroundStyle(Theme.Palette.lighter))"
        )
    }
}
