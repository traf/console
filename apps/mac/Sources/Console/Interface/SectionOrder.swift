import ConsoleKit
import Foundation
import Observation

/// The panel's sections: the order they're in, and which ones show. Both are kept for next time.
@MainActor @Observable
final class SectionOrder {
    /// Every section's name, with the hidden ones where they'd be.
    private(set) var names: [String]
    /// Whether a section has nothing in it for this user.
    @ObservationIgnored private let isEmpty: @MainActor (String) -> Bool
    @ObservationIgnored private let switches: [String: Switch]
    @ObservationIgnored private let defaults: UserDefaults
    private static let key = "sections"

    /// `names` is the order they come in, for whoever hasn't changed it.
    init(
        _ names: [String], defaults: UserDefaults = .standard,
        isEmpty: @escaping @MainActor (String) -> Bool = { _ in false }
    ) {
        self.isEmpty = isEmpty
        self.defaults = defaults
        self.names = Self.merge(defaults.stringArray(forKey: Self.key) ?? [], with: names)
        switches = Dictionary(
            uniqueKeysWithValues: names.map {
                ($0, Switch(id: "section.\($0)", startsOn: true, turnOn: {}, turnOff: {}, defaults: defaults))
            })
    }

    /// The ones settings lists.
    var listed: [String] { names.filter { !isEmpty($0) } }

    /// The ones on the panel.
    var shown: [String] { listed.filter(isShown) }

    /// The ones that aren't hidden. An empty one is among them, since it only finds out by looking.
    var awake: Set<String> { Set(names.filter(isShown)) }

    func isShown(_ name: String) -> Bool { switches[name]?.isOn ?? true }

    /// The switch that shows a section. Hiding one turns nothing in it off.
    func card(_ name: String) -> Card? {
        switches[name]?.card(glyph: .icon(.layoutTop), title: name, detail: "Show on the panel")
    }

    /// Puts all of them, or only the ones that show, in a new order. It's kept once saved.
    func arrange(_ order: [String]) { names = Self.place(order, in: names) }

    func save() { defaults.set(names, forKey: Self.key) }

    // MARK: Working it out

    /// The saved order, without sections that are gone. A new one goes after the one it comes after by default.
    nonisolated static func merge(_ saved: [String], with names: [String]) -> [String] {
        var order = saved.filter(names.contains)
        for (index, name) in names.enumerated() where !order.contains(name) {
            let before = index > 0 ? order.firstIndex(of: names[index - 1]) : nil
            order.insert(name, at: before.map { $0 + 1 } ?? 0)
        }
        return order
    }

    /// Any left out of the new order, such as hidden ones, keep their place.
    nonisolated static func place(_ order: [String], in names: [String]) -> [String] {
        var next = order.makeIterator()
        return names.map { order.contains($0) ? next.next() ?? $0 : $0 }
    }
}
