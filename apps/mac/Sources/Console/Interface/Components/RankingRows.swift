import ConsoleKit
import SwiftUI

/// A list's rows on its own card: a row per entry with its icon, name and value.
/// Hovering a row swaps the value for its action, such as Quit. Rows not loaded yet are held as placeholders so
/// the card never changes height.
struct RankingRows: View {
    let ranking: Ranking

    var body: some View {
        ForEach(0..<ranking.length, id: \.self) { index in
            if index > 0 { RowSeparator() }
            if index < ranking.entries.count {
                RankingRow(entry: ranking.entries[index])
            } else {
                RankingRow(entry: .init(id: "\(index)", glyph: .icon(.logo), title: "Loading app", value: "0.0 GB"))
                    .redacted(reason: .placeholder)
            }
        }
        .animation(Theme.Motion.reading, value: ranking.entries.map(\.id))
    }
}

private struct RankingRow: View {
    let entry: Ranking.Entry
    @State private var hovering = false
    @State private var isConfirming = false
    @Environment(\.openItems) private var openItems

    /// A row made of items opens them; any other does its own action.
    private var action: Action? {
        guard let items = entry.items else { return entry.action }
        return items.entries.isEmpty ? nil : Action("Review") { openItems(entry.id) }
    }

    var body: some View {
        Row(glyph: entry.glyph, title: entry.title, detail: entry.detail, info: entry.info, hovering: hovering) {
            // Value, action and progress share one slot at the action's height, so the row never moves.
            ZStack(alignment: .trailing) {
                if entry.isBusy {
                    ProgressView().controlSize(.mini).edgeFade()
                } else if hovering, let action {
                    ActionButton(title: isConfirming ? action.confirmation ?? action.title : action.title) {
                        if action.confirmation != nil, !isConfirming { return isConfirming = true }
                        isConfirming = false
                        action.perform()
                    }
                } else {
                    Text(entry.value).font(Theme.Typeface.value).foregroundStyle(.secondary)
                        .textTransition(entry.value)
                }
            }
            .frame(height: Theme.Size.chip)
        }
        .onHover {
            hovering = $0
            if !$0 { isConfirming = false }
        }
        // Rows are reused as the list changes, so a question asked about one entry never carries over to another.
        .onChange(of: entry.id) { isConfirming = false }
        .animation(Theme.Motion.hover, value: hovering)
        .accessibilityElement(children: .combine)
        .accessibilityHint(entry.info ?? "")
        .accessibilityActions {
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
