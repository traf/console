import ConsoleKit
import Foundation
import Testing

@testable import Console

/// The way between a card and the whole panel.
@MainActor
struct MorphTests {
    private let home = CGRect(x: 16, y: 180, width: 160, height: 104)
    private let full = CGRect(x: 0, y: 0, width: 360, height: 520)
    private let frame = 1.0 / 120

    /// Runs until it settles, or for ten seconds.
    private func run(_ morph: inout Morph, open: Bool, each: (Morph) -> Void = { _ in }) -> Int {
        for step in 1...1200 {
            let isThere = morph.move(open: open, for: frame)
            each(morph)
            if isThere { return step }
        }
        return .max
    }

    @Test func fillsThePanelAndLandsOnTheCard() {
        var morph = Morph(home: home, full: full)
        #expect(morph.frame == home)
        #expect(morph.opacity == 0)
        #expect(run(&morph, open: true) < 120)
        #expect(morph.frame == full)
        #expect(morph.corner == Theme.Radius.panel)
        #expect(morph.opacity == 1)
        #expect(run(&morph, open: false) < 120)
        #expect(morph.frame == home)
        #expect(morph.opacity == 0)
    }

    @Test func stretchesOnTheWay() {
        var morph = Morph(home: home, full: full)
        var roundest: CGFloat = 0
        _ = run(&morph, open: true) { roundest = max(roundest, $0.corner) }
        #expect(roundest > Theme.Radius.panel * 2)
    }

    @Test func neverShrinksBackAsItOpens() {
        var morph = Morph(home: home, full: full)
        var last = home
        var corner: CGFloat = 0
        _ = run(&morph, open: true) {
            #expect($0.frame.contains(last))
            #expect(full.contains($0.frame))
            last = $0.frame
            corner = abs($0.corner - Theme.Radius.panel) > 4 ? 0 : corner + 1
        }
        // The corner eases in rather than snapping to the panel's.
        #expect(corner > 1)
    }

    @Test func goesBackQuicklyWithoutShowingAgain() {
        var morph = Morph(home: home, full: full)
        _ = run(&morph, open: true)
        var last: CGFloat = 1
        let steps = run(&morph, open: false) {
            #expect($0.opacity <= last)
            last = $0.opacity
        }
        #expect(steps < 60)
    }

    @Test func changingYourMindDoesNotJump() {
        var morph = Morph(home: home, full: full)
        for _ in 0..<20 { _ = morph.move(open: true, for: frame) }
        let before = morph.frame
        _ = morph.move(open: false, for: frame)
        #expect(abs(morph.frame.width - before.width) < 80)
        #expect(run(&morph, open: false) < 120)
        #expect(morph.frame == home)
    }

    @Test(arguments: Ratio.allCases) func everyShapeCoversThePanelOnScreen(_ ratio: Ratio) {
        let screen = CGRect(x: 8, y: 8, width: 1496, height: 900)
        // In the middle, and near the right edge.
        for x in [600.0, 1140] {
            let panel = full.offsetBy(dx: x, dy: 380)
            let shape = panel.covered(by: ratio, within: screen)
            #expect(shape.contains(panel))
            #expect(screen.contains(shape))
            #expect(shape.maxY == panel.maxY)
            if let value = ratio.value { #expect(abs(shape.width / shape.height - value) < 0.01) }
        }
        #expect(full.covered(by: .auto, within: screen) == full)
    }

    @Test func onlyFadesForLessMotion() {
        var morph = Morph(home: home, full: full, isStill: true)
        _ = run(&morph, open: true) { #expect($0.frame == full) }
        #expect(morph.opacity == 1)
    }
}
