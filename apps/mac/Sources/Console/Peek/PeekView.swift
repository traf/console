import ConsoleKit
import SwiftUI

/// The window beside the panel: the row it belongs to, with what can be done about it, over its page.
struct PeekView: View {
    let peeking: Peeking
    @State private var isAsking = false

    /// As tall as a row on the panel.
    static let bar = Theme.Size.row + 2 * Theme.Space.compact
    static let size = CGSize(width: Theme.Size.peek.width, height: bar + Theme.Size.peek.height)

    var body: some View {
        // The row as it is now. Once it's gone, such as when its server stopped, the last look at it.
        let now = peeking.entry.flatMap { peeking.find($0.id) }
        VStack(spacing: 0) {
            if let entry = now?.peek == nil ? peeking.entry : now, let peek = entry.peek {
                Row(glyph: entry.glyph, title: entry.title, detail: entry.detail, info: entry.info) {
                    controls(entry, peek)
                }
                .frame(height: Self.bar)
                Rectangle().fill(Theme.Palette.line).frame(height: Theme.Size.line)
                // Another server can have the same address by now, so it's by row too.
                PeekPage(peek: peek).id([entry.id, peek.url.absoluteString]).transition(.opacity)
            }
        }
        .animation(Theme.Motion.page, value: peeking.entry?.id)
        .panelFrame(padded: false, width: Self.size.width)
        .onChange(of: peeking.entry?.id) { isAsking = false }
        .onChange(of: peeking.isOpen) { isAsking = false }
        // Its server stopped, or has nothing to show anymore.
        .onChange(of: now?.peek == nil) { if $1 { peeking.close() } }
    }

    /// The question grows into the space on its left, so the other two never move.
    private func controls(_ entry: Ranking.Entry, _ peek: Peek) -> some View {
        HStack(spacing: Theme.Space.cluster) {
            if entry.isBusy {
                ProgressView().controlSize(.mini).edgeFade()
            } else if let action = entry.action {
                AskingButton(action: action, isLarge: true, isAsking: $isAsking)
            }
            ActionButton(title: peek.open.title, isQuiet: true, isLarge: true) {
                peek.open.perform()
                peeking.close()
            }
            IconButton(icon: .crossMedium, label: "Close") { peeking.close() }
        }
    }
}
