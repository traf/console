import SwiftUI

/// One card of rows, split by hairlines that start at the text, like a native grouped list: a section's
/// readings and lists.
struct RowCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .glass(Theme.Palette.glass, in: Theme.Shape.inset)
            .clipShape(Theme.Shape.inset)
    }
}

/// The hairline between two rows on a `RowCard`, starting where the rows' text starts.
struct RowSeparator: View {
    /// Whether the rows have icons, so the hairline starts after them.
    var icons = true

    var body: some View {
        Rectangle().fill(Theme.Palette.line).frame(height: Theme.Size.line)
            .padding(.leading, Theme.Space.inset + (icons ? Theme.Size.icon + Theme.Space.compact : 0))
    }
}
