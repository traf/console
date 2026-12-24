import ConsoleKit
import SwiftUI

/// A list's rows on its own card: a row per entry with its icon, name and value.
/// Hovering a row swaps the value for its action, such as Quit. Rows not loaded yet are held as placeholders so
/// the card never changes height. In a whole list, a row that's gone folds away instead.
struct RankingRows: View {
    let ranking: Ranking
    /// Runs while the list ignores clicks, after a row has gone.
    @State private var settling: Task<Void, Never>?

    var body: some View {
        if ranking.isWhole { whole } else { top }
    }

    /// The rows stay, and what's on them changes.
    private var top: some View {
        ForEach(0..<ranking.length, id: \.self) { index in
            if index > 0 { RowSeparator() }
            if index < ranking.entries.count {
                RankingRow(entry: ranking.entries[index])
            } else {
                RankingRow(entry: .init(id: "\(index)", glyph: .icon(.logo), title: "Loading app", value: "0.0 GB"))
                    .redacted(reason: .placeholder)
            }
        }
        .animation(Theme.Motion.reading, value: ids)
    }

    private var ids: [String] { ranking.entries.map(\.id) }

    /// Every row is its own, and leaves with what it shows.
    private var whole: some View {
        ForEach(ranking.entries) { entry in
            VStack(spacing: 0) {
                if entry.id != ranking.entries.first?.id { RowSeparator() }
                RankingRow(entry: entry)
            }
            .transition(.modifier(active: Fold(share: 0), identity: Fold(share: 1)))
        }
        .allowsHitTesting(settling == nil)
        .onChange(of: ids) {
            guard !Set($0).isSubset(of: $1) else { return }
            settling?.cancel()
            settling = Task {
                try? await Task.sleep(for: Theme.Motion.settling)
                if !Task.isCancelled { settling = nil }
            }
        }
    }
}

/// A row closing from the bottom up, as fast as the ones below rise, so they never show through each other.
private struct Fold: ViewModifier {
    let share: CGFloat

    func body(content: Content) -> some View {
        content.opacity(share).mask { Rectangle().scaleEffect(y: share, anchor: .top) }
    }
}

private struct RankingRow: View {
    let entry: Ranking.Entry
    @State private var hovering = false
    @State private var isConfirming = false
    @State private var spot = Spot()
    @Environment(\.openItems) private var openItems
    @Environment(Peeking.self) private var peeking: Peeking?

    /// Its page is up, so it stays lit, and its button puts the page away.
    private var isPeeked: Bool { peeking?.isShowing(entry.id) == true }

    /// A row made of items opens them; any other does its own action.
    private var action: Action? {
        guard let items = entry.items else { return entry.action }
        return items.entries.isEmpty ? nil : Action("Review") { openItems(entry.id) }
    }

    var body: some View {
        Row(
            glyph: entry.glyph, title: entry.title, detail: entry.detail, info: entry.info,
            hovering: hovering || isPeeked
        ) {
            // Value, action and progress share one slot at the action's height, so the row never moves.
            ZStack(alignment: .trailing) {
                if entry.isBusy {
                    ProgressView().controlSize(.mini).edgeFade()
                } else if hovering || isPeeked, action != nil || entry.peek != nil {
                    HStack(spacing: Theme.Space.cluster) {
                        // Out of the way of the question, which needs the room and one clear answer.
                        if entry.peek != nil, !isConfirming {
                            ActionButton(title: isPeeked ? "Hide" : "Peek", isQuiet: action != nil) {
                                peeking?.toggle(entry, from: spot.view)
                            }
                        }
                        if let action { AskingButton(action: action, isAsking: $isConfirming) }
                    }
                } else {
                    Text(entry.value).font(Theme.Typeface.value).foregroundStyle(.secondary)
                        .textTransition(entry.value)
                }
            }
            .frame(height: Theme.Size.chip)
        }
        .background { if entry.peek != nil { Place { spot.view = $0 } } }
        .onHover {
            hovering = $0
            if !$0 { isConfirming = false }
        }
        // Rows are reused as the list changes, so a question asked about one entry never carries over to another.
        .onChange(of: entry.id) { isConfirming = false }
        .animation(Theme.Motion.hover, value: hovering || isPeeked)
        .accessibilityElement(children: .combine)
        .accessibilityHint(entry.info ?? "")
        .accessibilityActions {
            if !entry.isBusy {
                if let peek = entry.peek {
                    Button(isPeeked ? "Hide" : "Peek") { peeking?.toggle(entry, from: spot.view) }
                    Button(peek.open.title, action: peek.open.perform)
                }
                if let action { Button(action.confirmation ?? action.title, action: action.perform) }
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
