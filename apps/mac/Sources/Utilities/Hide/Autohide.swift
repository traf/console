import ConsoleKit
import Foundation
import Observation

/// Something macOS can tuck away until the pointer reaches its edge of the screen. It's a setting macOS has too, made
/// one click. macOS keeps it, so there's nothing to save or start again.
@MainActor @Observable
final class Autohide: Element {
    private let icon: Icon
    private let title: String
    private let detail: String
    private let closesPanel: Bool
    private let control: Switch

    init(
        id: String, icon: Icon, title: String, detail: String, closesPanel: Bool = false,
        set: @escaping @Sendable (Bool) -> Void, read: @escaping @Sendable () -> Bool
    ) {
        self.icon = icon
        self.title = title
        self.detail = detail
        self.closesPanel = closesPanel
        // Another process answers, so asking on the main thread would hold up the panel as it opens.
        let ask: @MainActor () async -> Bool = { await Task.detached { read() }.value }
        let change: @MainActor (Bool) async throws -> Void = { hidden in
            set(hidden)
            // Whoever does the hiding is another process, so it can take a moment to say so.
            for _ in 0..<10 {
                if await ask() == hidden { return }
                try await Task.sleep(for: .milliseconds(80))
            }
            guard await ask() == hidden else { throw Problem("Setting didn’t change. Try again") }
        }
        control = Switch(
            id: id, turnOn: { try await change(true) }, turnOff: { try await change(false) }, read: ask)
    }

    var card: Card {
        var card = control.card(glyph: .icon(icon), title: title, detail: detail)
        card.closesPanel = closesPanel
        return card
    }

    var notices: [Notice] { control.notices }
    func refresh() async { await control.refresh() }
}

extension Autohide {
    /// Closes the panel, since macOS keeps the menu bar out while one of its panels is open.
    static var menuBar: Autohide {
        Autohide(
            id: "menubar", icon: .layoutTop, title: "Hide menu bar", detail: "Move cursor up to show",
            closesPanel: true, set: MenuBar.setHidden, read: MenuBar.isHidden)
    }

    /// The edge isn't named, since the Dock can sit on either side too.
    static var dock: Autohide {
        Autohide(
            id: "dock", icon: .layoutBottom, title: "Hide Dock", detail: "Hover edge to show",
            set: Dock.setHidden, read: Dock.isHidden)
    }
}
