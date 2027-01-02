import Foundation
import Testing

@testable import Console

/// The order of the panel's sections and which show, kept in made-up settings.
@MainActor
final class SectionsTests {
    private let id = "SectionsTests.\(UUID().uuidString)"
    private let names = ["Power", "Tools", "Interface", "Storage"]
    private var defaults: UserDefaults { UserDefaults(suiteName: id)! }
    deinit { UserDefaults.standard.removePersistentDomain(forName: id) }

    private func sections() -> Sections {
        let sections = Sections(SectionOrder(names, defaults: defaults))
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

    /// Its switch changes in a task of its own.
    private func flip(_ name: String, in sections: Sections) async throws {
        let order = sections.order, before = order.isShown(name)
        order.card(name)?.toggle()
        for _ in 0..<100 where order.isShown(name) == before { try await Task.sleep(for: .milliseconds(10)) }
        #expect(order.isShown(name) != before)
    }

    @Test func aHiddenSectionStaysHiddenAndComesBackInPlace() async throws {
        let first = sections()
        #expect(first.names == names)
        try await flip("Tools", in: first)
        #expect(first.names == ["Power", "Interface", "Storage"])
        let second = sections()
        #expect(second.names == ["Power", "Interface", "Storage"])
        try await flip("Tools", in: second)
        #expect(second.names == names)
    }

    @Test func movingPassesOverHiddenSections() async throws {
        let sections = sections()
        try await flip("Tools", in: sections)
        #expect(sections.canMove("Interface", by: -1))
        sections.move("Interface", by: -1)
        #expect(sections.names == ["Interface", "Power", "Storage"])
        #expect(!sections.canMove("Interface", by: -1))
        #expect(sections.order.names == ["Interface", "Tools", "Power", "Storage"])
    }

    @Test func draggingLeavesNoRoomForHiddenSections() async throws {
        let sections = sections()
        try await flip("Tools", in: sections)
        // Power is 100 tall and a section's gap below it, so the next one starts at 124.
        sections.drag("Interface", from: 124, to: 60)
        #expect(sections.lifted?.top == 60)
        #expect(sections.names == ["Interface", "Power", "Storage"])
        sections.drop()
        #expect(self.sections().order.names == ["Interface", "Tools", "Power", "Storage"])
    }

    @Test func movingARowInSettingsMovesTheSection() async throws {
        let panel = sections()
        try await flip("Tools", in: panel)
        let rows = Sections(panel.order, gap: 1, includesHidden: true)
        for name in names { rows.measure(name, height: 48) }
        #expect(rows.names == names)
        // Hidden ones can be moved too. Rows are 48 tall and 1 apart, so the second starts at 49.
        rows.drag("Tools", from: 60, to: 160)
        #expect(rows.lifted?.top == 149)
        #expect(rows.names == ["Power", "Interface", "Storage", "Tools"])
        rows.drop()
        rows.move("Storage", by: -1)
        #expect(panel.names == ["Power", "Storage", "Interface"])
        #expect(sections().order.names == ["Power", "Storage", "Interface", "Tools"])
    }

    @Test func anEmptySectionIsNowhereButKeepsItsPlace() {
        let order = SectionOrder(names, defaults: defaults) { $0 == "Tools" }
        let rows = Sections(order, includesHidden: true)
        #expect(Sections(order).names == ["Power", "Interface", "Storage"])
        #expect(rows.names == ["Power", "Interface", "Storage"])
        rows.move("Interface", by: -1)
        #expect(sections().names == ["Interface", "Tools", "Power", "Storage"])
        // It's still asked, which is how it finds out it has something.
        #expect(order.awake.contains("Tools"))
    }

    @Test func newSectionsGoWhereTheyBelongAndOldOnesGo() {
        #expect(SectionOrder.merge([], with: names) == names)
        #expect(
            SectionOrder.merge(["Storage", "Gone", "Interface", "Power"], with: names)
                == ["Storage", "Interface", "Power", "Tools"])
        #expect(SectionOrder.merge(["Storage", "Tools"], with: names) == ["Power", "Storage", "Tools", "Interface"])
    }
}
