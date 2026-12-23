import SwiftUI

/// The order of the panel's sections, which the user can change by dragging and which is kept for next time.
@MainActor @Observable
final class Sections {
    /// Every section's name, in the order they show.
    private(set) var names: [String]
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
    @ObservationIgnored private let defaults: UserDefaults
    private static let key = "sections"

    /// `names` is the order they come in, for whoever hasn't changed it.
    init(_ names: [String], defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.names = Self.merge(defaults.stringArray(forKey: Self.key) ?? [], with: names)
    }

    func measure(_ name: String, height: CGFloat) { heights[name] = height }

    // MARK: Dragging

    /// The pointer moved, from `start`, both down from the panel's top.
    func drag(_ name: String, from start: CGFloat, to now: CGFloat) {
        pointer = now
        if lifted == nil {
            let before = names.prefix { $0 != name }.map { heights[$0] ?? 0 }
            let top = Self.slots(before).last ?? 0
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
        save()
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
        let slots = Self.slots(others.map { heights[$0] ?? 0 })
        var order = others
        order.insert(lifted.name, at: Self.nearest(to: lifted.top, in: slots))
        if order != names { withAnimation(Theme.Motion.page) { names = order } }
    }

    /// Scrolls while the pointer is near the top or bottom, faster the closer it gets.
    private func scrollAtEdges() {
        scrolling?.cancel()
        scrolling = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let top = Theme.Size.header + Theme.Space.section, bottom = reading.height - Theme.Space.section * 2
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
        guard canMove(name, by: places), let index = names.firstIndex(of: name) else { return }
        top = name
        withAnimation(Theme.Motion.page) { names.swapAt(index, index + places) }
        save()
    }

    // MARK: Working it out

    private func save() { defaults.set(names, forKey: Self.key) }

    /// The saved order, without sections that are gone. A new one goes after the one it comes after by default.
    nonisolated static func merge(_ saved: [String], with names: [String]) -> [String] {
        var order = saved.filter(names.contains)
        for (index, name) in names.enumerated() where !order.contains(name) {
            let before = index > 0 ? order.firstIndex(of: names[index - 1]) : nil
            order.insert(name, at: before.map { $0 + 1 } ?? 0)
        }
        return order
    }

    /// Where a section's top can go among others this tall: above each, and below the last.
    nonisolated static func slots(_ heights: [CGFloat]) -> [CGFloat] {
        heights.reduce(into: [0]) { $0.append($0.last! + $1 + Theme.Space.section) }
    }

    nonisolated static func nearest(to top: CGFloat, in slots: [CGFloat]) -> Int {
        slots.indices.min { abs(slots[$0] - top) < abs(slots[$1] - top) } ?? 0
    }
}
