import AppKit

/// The keys of a keyboard shortcut: one key, by its place on the keyboard, and the modifiers held with it.
struct Keys: Equatable {
    let code: UInt16
    let modifiers: NSEvent.ModifierFlags

    static let modifiers: NSEvent.ModifierFlags = [.control, .option, .shift, .command]

    init(code: UInt16, modifiers: NSEvent.ModifierFlags) {
        self.code = code
        self.modifiers = modifiers.intersection(Self.modifiers)
    }

    /// Whether every app can spare them. A key alone, or with only ⇧ or ⌘, is for typing or an app's own menus.
    var isFree: Bool {
        !modifiers.isDisjoint(with: [.control, .option]) || modifiers == [.shift, .command]
            || Self.functionKeys.contains(code)
    }

    /// As macOS writes them in menus, in its order.
    var symbols: String {
        let held: [(NSEvent.ModifierFlags, String)] = [
            (.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘"),
        ]
        return held.filter { modifiers.contains($0.0) }.map(\.1).joined() + key
    }

    /// What the key types on the keyboard layout in use.
    private var key: String {
        if let name = Self.names[code] { return name }
        if let index = Self.functionKeys.firstIndex(of: code) { return "F\(index + 1)" }
        let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true).flatMap(NSEvent.init(cgEvent:))
        return event?.characters(byApplyingModifiers: [])?.uppercased() ?? "?"
    }

    /// Keys that type nothing you can see.
    private static let names: [UInt16: String] = [
        36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋", 76: "⌤", 115: "↖", 116: "⇞", 117: "⌦", 119: "↘", 121: "⇟",
        123: "←", 124: "→", 125: "↓", 126: "↑",
    ]
    /// F1 to F20.
    private static let functionKeys: [UInt16] = [
        122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90,
    ]
}
