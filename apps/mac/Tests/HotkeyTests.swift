import AppKit
import Testing

@testable import Console

/// The shortcut that opens Console, kept in made-up settings. It never listens for real keys here.
@MainActor
final class HotkeyTests {
    private let id = "HotkeyTests.\(UUID().uuidString)"
    private var defaults: UserDefaults { UserDefaults(suiteName: id)! }
    deinit { UserDefaults.standard.removePersistentDomain(forName: id) }

    @Test func startsAsOptionC() {
        #expect(Hotkey(defaults: defaults).keys == Keys(code: 8, modifiers: .option))
    }

    @Test func remembersNewKeysAndBeingOff() {
        let keys = Keys(code: 49, modifiers: [.control, .shift])
        Hotkey(defaults: defaults).keys = keys
        #expect(Hotkey(defaults: defaults).keys == keys)
        Hotkey(defaults: defaults).keys = nil
        #expect(Hotkey(defaults: defaults).keys == nil)
    }

    @Test func leavesTypingAndMenusAlone() {
        for modifiers: NSEvent.ModifierFlags in [[], .shift, .command, .capsLock] {
            #expect(!Keys(code: 8, modifiers: modifiers).isFree)
        }
        for modifiers: NSEvent.ModifierFlags in [.option, .control, [.shift, .command], [.option, .command]] {
            #expect(Keys(code: 8, modifiers: modifiers).isFree)
        }
        #expect(Keys(code: 96, modifiers: []).isFree)
    }

    @Test func readsLikeAMenu() {
        #expect(Keys(code: 49, modifiers: [.command, .shift, .option, .control]).symbols == "⌃⌥⇧⌘Space")
        #expect(Keys(code: 96, modifiers: .function).symbols == "F5")
    }
}
