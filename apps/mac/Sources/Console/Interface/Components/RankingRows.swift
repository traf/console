import ConsoleKit
import SwiftUI

/// A list's rows on its own card: a row per entry with its icon, name and value.
/// Hovering a row swaps the value for its action, such as Quit. Rows not loaded yet are held as placeholders so
/// the card never changes height.
struct RankingRows: View {
    let ranking: Ranking
    /// The row whose page is up, by its ID. One at a time.
    @State private var peeked: String?

    var body: some View {
        ForEach(0..<ranking.length, id: \.self) { index in
            if index > 0 { RowSeparator() }
            if index < ranking.entries.count {
                let entry = ranking.entries[index]
                RankingRow(
                    entry: entry,
                    isPeeking: Binding {
                        peeked == entry.id
                    } set: {
                        peeked = $0 ? entry.id : nil
                    })
            } else {
                RankingRow(
                    entry: .init(id: "\(index)", glyph: .icon(.logo), title: "Loading app", value: "0.0 GB"),
                    isPeeking: .constant(false)
                )
                .redacted(reason: .placeholder)
            }
        }
        .animation(Theme.Motion.reading, value: ranking.entries.map(\.id))
        .onDisappear { peeked = nil }
    }
}

private struct RankingRow: View {
    let entry: Ranking.Entry
    /// Its page is up, so it stays as if hovered.
    @Binding var isPeeking: Bool
    @State private var hovering = false
    @Environment(\.openItems) private var openItems

    private var isActive: Bool { hovering || isPeeking }

    /// A row made of items opens them; any other does its own action.
    private var action: Action? {
        guard let items = entry.items else { return entry.action }
        return items.entries.isEmpty ? nil : Action("Review") { openItems(entry.id) }
    }

    var body: some View {
        Row(glyph: entry.glyph, title: entry.title, detail: entry.detail, info: entry.info, hovering: isActive) {
            HStack(spacing: Theme.Space.compact) {
                // Value, action and progress share one slot at the action's height, so the row never moves.
                ZStack(alignment: .trailing) {
                    if entry.isBusy {
                        ProgressView().controlSize(.mini).edgeFade()
                    } else if isActive, let action {
                        HStack(spacing: Theme.Space.compact) {
                            if entry.page != nil { PeekButton(entry: entry, isShown: $isPeeking) }
                            AskingButton(action: action) { isPeeking = false }
                                // Rows are reused as the list changes, so a question about one entry never carries over.
                                .id(entry.id)
                        }
                    } else {
                        Text(entry.value).font(Theme.Typeface.value).foregroundStyle(.secondary)
                            .textTransition(entry.value)
                    }
                }
                // Stays while the action shows, so the pointer can reach it.
                if let more = entry.more { InfoMark(text: more.text, label: more.mark) }
            }
            .lineLimit(1)
            .fixedSize()
            .frame(height: Theme.Size.chip)
        }
        .onHover { hovering = $0 }
        .animation(Theme.Motion.hover, value: isActive)
        .accessibilityElement(children: .combine)
        .accessibilityHint(entry.info ?? entry.more?.text ?? "")
        .accessibilityActions {
            if let page = entry.page { Button(PeekView.browser) { NSWorkspace.shared.open(page) } }
            if let action, !entry.isBusy {
                Button(action.confirmation ?? action.title, action: action.perform)
            }
        }
    }
}

extension EnvironmentValues {
    /// Opens the page listing what a row is made of.
    @Entry var openItems = OpenItems()
}

/// Opens the page listing what a row is made of, by the row's ID. One per panel, so views never need to redraw
/// when it's handed down again.
struct OpenItems: Equatable {
    var open: @MainActor (String) -> Void = { _ in }

    @MainActor func callAsFunction(_ id: String) { open(id) }
    static func == (_: Self, _: Self) -> Bool { true }
}
