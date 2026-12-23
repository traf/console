import Testing

@testable import Console

/// The fade at the panel's bottom.
@MainActor
struct BottomFadeTests {
    @Test func neverDimsTheLastRow() {
        #expect(BottomFade.height(left: 0) == Theme.Space.edge)
        #expect(BottomFade.height(left: -20) == Theme.Space.edge)
        #expect(BottomFade.height(left: 400) == Theme.Size.footer)
    }

    @Test func goesFromNothingToEverything() {
        #expect(BottomFade.opacity(at: -1) == 0)
        #expect(BottomFade.opacity(at: 0.5) == 0.75)
        #expect(BottomFade.opacity(at: 2) == 1)
    }
}
