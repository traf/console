import Foundation
import Testing

@testable import Console

/// The permission guide in System Settings, wrong turns included.
@MainActor
struct WalkthroughTests {
    private typealias Windows = SystemSettings.Windows

    private static let main = NSRect(x: 100, y: 200, width: 740, height: 700)
    private let list = Windows(main: main)
    private let start = ContinuousClock.now

    @Test func usingThePageKeepsPointing() {
        var walk = Walkthrough(at: start)
        walk.see(list, at: start)
        walk.click(at: NSPoint(x: 800, y: 820), in: list)
        #expect(!walk.isLost)
        #expect(!walk.isAway)
    }

    @Test(arguments: [NSPoint(x: 150, y: 400), NSPoint(x: 370, y: 880)])
    func leavingThePageStopsPointing(detour: NSPoint) {
        var walk = Walkthrough(at: start)
        walk.click(at: detour, in: list)
        #expect(walk.isLost)
    }

    @Test func scrollingStopsPointing() {
        var walk = Walkthrough(at: start)
        walk.scroll(at: NSPoint(x: 600, y: 400), in: list)
        #expect(walk.isLost)
    }

    @Test func clicksInADialogDontCount() {
        var walk = Walkthrough(at: start)
        let asking = Windows(main: Self.main, dialog: NSRect(x: 140, y: 400, width: 260, height: 320))
        walk.click(at: NSPoint(x: 150, y: 420), in: asking)
        #expect(!walk.isLost)
    }

    @Test func resizingMovesTheRow() {
        var walk = Walkthrough(at: start)
        walk.see(list, at: start)
        var moved = Self.main.offsetBy(dx: 40, dy: 10)
        walk.see(Windows(main: moved), at: start)
        #expect(!walk.isLost)
        moved.size.height += 100
        walk.see(Windows(main: moved), at: start)
        #expect(walk.isLost)
    }

    @Test func closingSettingsIsNoticedAndRecovered() {
        var walk = Walkthrough(at: start)
        walk.see(list, at: start)
        walk.see(Windows(), at: start + .seconds(1))
        #expect(!walk.isAway)
        walk.see(Windows(), at: start + .seconds(3))
        #expect(walk.isAway)
        walk.see(list, at: start + .seconds(4))
        #expect(!walk.isAway)
    }
}
