/// One tool in Console. Each lives in its own module under `Sources/Utilities` and is listed once in
/// `Console.utilities`. Make conformers `@Observable` so the panel follows their state.
@MainActor
public protocol Utility: AnyObject {
    /// Section label in the panel.
    var name: String { get }
    /// A small icon beside the section label.
    var icon: Icon { get }
    /// There's nothing in it for this user, so its section isn't on the panel or in settings.
    var isEmpty: Bool { get }
    /// Live readings, shown as cards side by side above the switches.
    var meters: [Meter] { get }
    /// Switches, shown as rows on one card per section.
    var cards: [Card] { get }
    /// Read-only lists shown under the cards.
    var rankings: [Ranking] { get }
    /// Status or problems that need the user, shown under the cards.
    var notices: [Notice] { get }
    /// Something running that the user should see without opening the panel, such as keeping the Mac awake. The
    /// menu bar icon shows it.
    var status: Status? { get }
    /// Nothing is running that a restart would cut short, so Console may update itself.
    var isIdle: Bool { get }
    /// What's running now, for `resume` to bring back when Console reopens after an update; nil when nothing is.
    var resumption: String? { get }
    func resume(_ value: String)
    /// Releases whatever the utility holds before quit. Throwing cancels the quit and shows the error.
    func shutdown() async throws
    /// Re-reads macOS, so the cards show the real state while the panel is closed, for other apps asking.
    func refresh() async
    /// The panel opened or closed. Live readings refresh only while it's open.
    func panelDidOpen()
    func panelDidClose()
}

public extension Utility {
    var isEmpty: Bool { false }
    var meters: [Meter] { [] }
    var cards: [Card] { [] }
    var rankings: [Ranking] { [] }
    var notices: [Notice] { [] }
    var status: Status? { nil }
    var isIdle: Bool { status == nil }
    var resumption: String? { nil }
    func resume(_ value: String) {}
    func shutdown() async throws {}
    func refresh() async {}
    func panelDidOpen() {}
    func panelDidClose() {}
}
