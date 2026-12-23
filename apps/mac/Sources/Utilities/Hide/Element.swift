import ConsoleKit

/// One thing Hide can hide. Each lives in its own folder under `Hide/` and is listed once in `Hide.elements`.
/// Titles say what turning it on does, since a switch beside a bare noun reads as showing it: "Hide menu bar".
/// Make conformers `@Observable` so their card follows their state.
@MainActor
protocol Element: AnyObject {
    var card: Card { get }
    var notices: [Notice] { get }
    /// Re-reads macOS, so the card shows the real state even when something else changed it.
    func refresh() async
}

extension Element {
    func refresh() async {}
}
