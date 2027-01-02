import AppKit
import ConsoleKit

/// Everything a linked phone can see and do: Stim's switches, how they are, what went wrong with them, and the theme to
/// draw them in. Nothing else in Console is within its reach.
@MainActor
final class Remote {
    struct Request: Equatable {
        let title: String
        let isOn: Bool
    }

    struct State: Encodable, Equatable {
        let switches: [Toggle]
        let notices: [String]
        let style: Style

        /// What's picked in settings, so the phone looks the same.
        struct Style: Encodable, Equatable {
            let look: String
            let appearance: String
            let tint: [String: String]

            static var picked: Style {
                let tint = ToggleColor.picked
                return Style(
                    look: Look.picked.rawValue, appearance: Appearance.picked.rawValue,
                    tint: ["light": tint.hex(in: .aqua), "dark": tint.hex(in: .darkAqua)])
            }
        }

        struct Toggle: Encodable, Equatable {
            let title: String
            let detail: String
            let icon: String
            let isOn: Bool
            let isBusy: Bool
        }
    }

    private let stim: any Utility
    private var last: Task<Void, Never>?

    init(stim: any Utility) { self.stim = stim }

    var section: String { stim.name }

    var state: State {
        State(
            switches: cards.compactMap { card in
                guard case .icon(let icon) = card.glyph else { return nil }
                return .init(
                    title: card.title, detail: card.detail, icon: icon.rawValue, isOn: card.isOn, isBusy: card.isBusy)
            }, notices: stim.notices.map(\.text), style: .picked)
    }

    func refresh() async { await stim.refresh() }

    /// To what was asked for, so asking twice doesn't undo it. One at a time, in order: each switch changes what the other
    /// one's tap means.
    func perform(_ request: Request) async {
        guard cards.contains(where: { $0.title == request.title }) else { return }
        let task = Task { [last, stim] in
            await last?.value
            // What went wrong shows as a notice, on the phone as on the panel.
            _ = try? await Scripting.turn(request.title, on: request.isOn, among: [stim])
        }
        last = task
        await task.value
    }

    private var cards: [Card] { stim.cards.filter { !$0.opens } }
}
