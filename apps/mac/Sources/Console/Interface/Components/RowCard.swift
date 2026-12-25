import SwiftUI

/// One card of rows, split by lines that start at the text, like a native grouped list: a section's
/// readings and lists. In Mono, each row is a block of its own.
struct RowCard<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.look) private var look

    var body: some View {
        let rows = VStack(spacing: 0) { content }.frame(maxWidth: .infinity, alignment: .leading)
        switch look {
        case .glass, .dot: rows.glass(look.glass, in: look.card).clipShape(look.card)
        case .mono: rows
        }
    }
}

/// The line between two rows on a `RowCard`, starting where the rows' text starts.
struct RowSeparator: View {
    /// Whether the rows have icons, so the line starts after them.
    var icons = true

    var body: some View {
        SeparatorLine().padding(.leading, Theme.Space.inset + (icons ? Theme.Size.icon + Theme.Space.compact : 0))
    }
}
