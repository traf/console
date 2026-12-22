import ConsoleKit

/// One thing Hide can hide. Each lives in its own folder under `Hide/` and is listed once in `Hide.elements`.
/// Make conformers `@Observable` so their card follows their state.
@MainActor
protocol Element: AnyObject {
    var card: Card { get }
    var notices: [Notice] { get }
    /// Re-reads macOS, so the card shows the real state even when something else changed it.
    func refresh()
}

extension Element {
    func refresh() {}
}

/// Every Hide card says what it hides as an action, on or off, since the switch shows which: "Hide icons &
/// widgets", "Hide from menu bar".
enum Hidden {
    static func detail(_ what: String) -> String { "Hide \(what.prefix(1).lowercased() + what.dropFirst())" }
}
