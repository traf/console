import SwiftUI

/// Dragging the panel's sections into another order: the sections themselves, or their rows in settings.
@MainActor @Observable
final class Sections {
    let order: SectionOrder
    /// Between one and the next.
    let gap: CGFloat
    /// Settings lists the hidden ones too.
    private let includesHidden: Bool
    /// The section being dragged, and where its top is.
    private(set) var lifted: Lifted?
    /// The one dragged last stays above the others, so it doesn't slip under them as it lands.
    private(set) var top: String?
    var scroll = ScrollPosition(edge: .top)

    struct Lifted: Equatable {
        let name: String
        var top: CGFloat
    }

    /// How far the page is scrolled, how far it can be, and how much of it shows.
    struct Reading: Equatable {
        var offset: CGFloat = 0
        var end: CGFloat = 0
        var height: CGFloat = 0
    }

    @ObservationIgnored private var heights: [String: CGFloat] = [:]
    @ObservationIgnored private var reading = Reading()
    @ObservationIgnored private var pointer: CGFloat = 0
    /// From the section's top to where it was grabbed.
    @ObservationIgnored private var grip: CGFloat = 0
    @ObservationIgnored private var scrolling: Task<Void, Never>?

    init(_ order: SectionOrder, gap: CGFloat = Theme.Space.section, includesHidden: Bool = false) {
        self.order = order
        self.gap = gap
        self.includesHidden = includesHidden
    }

    /// The names of the ones here, in order.
    var names: [String] { includesHidden ? order.listed : order.shown }

    func measure(_ name: String, height: CGFloat) { heights[name] = height }

    // MARK: Dragging

    /// The pointer moved, from `start`, both down from the panel's top.
    func drag(_ name: String, from start: CGFloat, to now: CGFloat) {
        pointer = now
        if lifted == nil {
            let before = names.prefix { $0 != name }.map { heights[$0] ?? 0 }
            let top = Self.slots(before, gap: gap).last ?? 0
            grip = start + reading.offset - top
            self.top = name
            withAnimation(Theme.Motion.toggle) { lifted = Lifted(name: name, top: top) }
            scrollAtEdges()
        }
        follow()
    }

    func drop() {
        guard lifted != nil else { return }
        scrolling?.cancel()
        withAnimation(Theme.Motion.page) { lifted = nil }
        order.save()
    }

    /// The page moves under a still pointer too.
    func didScroll(_ reading: Reading) {
        self.reading = reading
        follow()
    }

    private func follow() {
        guard var lifted else { return }
        lifted.top = pointer + reading.offset - grip
        self.lifted = lifted
        let others = names.filter { $0 != lifted.name }
        let slots = Self.slots(others.map { heights[$0] ?? 0 }, gap: gap)
        var next = others
        next.insert(lifted.name, at: Self.nearest(to: lifted.top, in: slots))
        if next != names { withAnimation(Theme.Motion.page) { order.arrange(next) } }
    }

    /// Scrolls while the pointer is near the top or bottom, faster the closer it gets.
    private func scrollAtEdges() {
        scrolling?.cancel()
        scrolling = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                // The pointer is measured from the panel's top, and the page's height without the header.
                let top = Theme.Size.header + Theme.Space.section
                let bottom = Theme.Size.header + reading.height - Theme.Space.section * 2
                let past = pointer < top ? pointer - top : max(pointer - bottom, 0)
                let step = min(max(past * Theme.Motion.edgeScroll, -Theme.Motion.edgeStep), Theme.Motion.edgeStep)
                let next = min(max(reading.offset + step, 0), max(reading.end, 0))
                if next != reading.offset { scroll.scrollTo(y: next) }
                try? await Task.sleep(for: Theme.Motion.frame)
            }
        }
    }

    // MARK: Without dragging

    func canMove(_ name: String, by places: Int) -> Bool {
        names.firstIndex(of: name).map { names.indices.contains($0 + places) } ?? false
    }

    func move(_ name: String, by places: Int) {
        var next = names
        guard let index = next.firstIndex(of: name), next.indices.contains(index + places) else { return }
        top = name
        next.swapAt(index, index + places)
        withAnimation(Theme.Motion.page) { order.arrange(next) }
        order.save()
    }

    // MARK: Working it out

    /// Where a section's top can go among others this tall: above each, and below the last.
    nonisolated static func slots(_ heights: [CGFloat], gap: CGFloat = Theme.Space.section) -> [CGFloat] {
        heights.reduce(into: [0]) { $0.append($0.last! + $1 + gap) }
    }

    nonisolated static func nearest(to top: CGFloat, in slots: [CGFloat]) -> Int {
        slots.indices.min { abs(slots[$0] - top) < abs(slots[$1] - top) } ?? 0
    }
}
