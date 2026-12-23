import ConsoleKit

/// Hides parts of macOS that are hard or impossible to hide in System Settings. Each is an `Element` with one card;
/// all of them are lasting preferences, kept across quits and restored when switched off.
@MainActor
public final class Hide: Utility {
    /// Every hideable element this macOS has, in card order.
    private let elements: [any Element] = {
        // macOS shows the indicator only since 27.3, and app menus haven't been tried on anything older.
        guard #available(macOS 27.3, *) else { return [Autohide.dock, Tweak.desktop, Autohide.menuBar] }
        return [Autohide.dock, Tweak.desktop, Autohide.menuBar, Tweak.appMenus, ProtectionOverride()]
    }()

    public init() {}

    public var name: String { "Interface" }
    public var icon: Icon { .window }
    /// Hiding is a lasting preference rather than a session, so it never counts toward the active badge.
    public var cards: [Card] { elements.map(\.card) }
    public var notices: [Notice] { elements.flatMap(\.notices) }
    public func refresh() async { for element in elements { await element.refresh() } }
    public func panelDidOpen() { Task { await refresh() } }
}
