import AppKit
import ConsoleKit
import Testing

@testable import Console

/// Where the window beside the panel goes. The screens are made up.
@MainActor
struct PeekTests {
    private let screen = NSRect(x: 0, y: 0, width: 1470, height: 900)

    @Test func goesOnThePanelsLeftWithTheirTopsLevel() {
        let panel = NSRect(x: 1000, y: 360, width: 360, height: 528)
        let frame = Peeking.frame(beside: panel, within: screen)
        #expect(frame.maxX == panel.minX - 8)
        #expect(frame.maxY == panel.maxY)
    }

    @Test func goesOnTheRightWhenTheLeftHasNoRoom() {
        let panel = NSRect(x: 300, y: 360, width: 360, height: 528)
        #expect(Peeking.frame(beside: panel, within: screen).minX == panel.maxX + 8)
    }

    @Test func keepsItsButtonsOnASmallScreen() {
        let small = NSRect(x: 0, y: 0, width: 900, height: 400)
        let frame = Peeking.frame(beside: NSRect(x: 400, y: 100, width: 360, height: 300), within: small)
        #expect(frame.minX == small.minX)
        #expect(frame.maxY == 400)
    }

    @Test func nothingShowsWithoutThePanel() {
        let peeking = Peeking()
        let peek = Peek(url: URL(filePath: "/"), open: Action("Open in browser") {})
        peeking.toggle(
            Ranking.Entry(id: "shop", glyph: .icon(.window), title: "shop", value: "", peek: peek), from: NSView())
        #expect(!peeking.isOpen)
        #expect(peeking.entry == nil)
    }
}
