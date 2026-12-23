import Foundation
import Testing

@testable import Console

/// The order of the panel's sections, kept in made-up settings.
@MainActor
final class SectionsTests {
    private let id = "SectionsTests.\(UUID().uuidString)"
    private let names = ["Power", "Tools", "Interface", "Storage"]
    private var defaults: UserDefaults { UserDefaults(suiteName: id)! }
    deinit { UserDefaults.standard.removePersistentDomain(forName: id) }

    private func sections() -> Sections {
        let sections = Sections(names, defaults: defaults)
        for name in names { sections.measure(name, height: 100) }
        sections.didScroll(.init(offset: 0, end: 0, height: 520))
        return sections
    }

    @Test func remembersTheOrderAfterReopening() {
        let first = sections()
        #expect(first.names == names)
        first.drag("Storage", from: 400, to: 380)
        first.drag("Storage", from: 400, to: 10)
        #expect(first.names == ["Storage", "Power", "Tools", "Interface"])
        first.drop()
        #expect(first.lifted == nil)
        #expect(sections().names == ["Storage", "Power", "Tools", "Interface"])
    }

    @Test func movesOnlyPastHalfOfTheNext() {
        let sections = sections()
        sections.drag("Power", from: 0, to: 60)
        #expect(sections.names == names)
        sections.drag("Power", from: 0, to: 64)
        #expect(sections.names == ["Tools", "Power", "Interface", "Storage"])
        sections.drag("Power", from: 0, to: 0)
        #expect(sections.names == names)
        sections.drop()
    }

    @Test func followsThePageScrollingUnderneath() {
        let sections = sections()
        sections.drag("Power", from: 0, to: 4)
        sections.didScroll(.init(offset: 250, end: 300, height: 520))
        #expect(sections.lifted?.top == 254)
        #expect(sections.names.firstIndex(of: "Power") == 2)
        sections.drop()
    }

    @Test func movesWithoutDragging() {
        let sections = sections()
        #expect(!sections.canMove("Power", by: -1))
        sections.move("Power", by: 1)
        #expect(sections.names == ["Tools", "Power", "Interface", "Storage"])
        #expect(self.sections().names == sections.names)
    }

    @Test func newSectionsGoWhereTheyBelongAndOldOnesGo() {
        #expect(Sections.merge([], with: names) == names)
        #expect(
            Sections.merge(["Storage", "Gone", "Interface", "Power"], with: names)
                == ["Storage", "Interface", "Power", "Tools"])
        #expect(Sections.merge(["Storage", "Tools"], with: names) == ["Power", "Storage", "Tools", "Interface"])
    }
}
