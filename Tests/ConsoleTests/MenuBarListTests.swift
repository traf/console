import Foundation
import Testing

@testable import Hide

/// On a made-up list in a temporary folder, never Control Center's own.
struct MenuBarListTests {
    private let domain = FileManager.default.temporaryDirectory.appending(path: "menu-bar-\(UUID().uuidString)").path
    private let app = "com.example.icon"
    private let other: [Any] = [["bundle": ["_0": "com.example.other"]], ["isAllowed": true, "future": 7]]

    private func write(_ values: [String: Any]) throws {
        for (key, value) in values {
            CFPreferencesSetValue(
                key as CFString, value as CFPropertyList, domain as CFString, kCFPreferencesCurrentUser,
                kCFPreferencesAnyHost)
        }
        try #require(CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost))
    }

    private func write(list: [Any]) throws {
        try write([
            "trackedApplications": PropertyListSerialization.data(fromPropertyList: list, format: .binary, options: 0)
        ])
    }

    private func read() throws -> MenuBarList { try #require(MenuBarList(domain: domain)) }

    @Test func unreadableSettingsAreNeverAnEmptyList() throws {
        #expect(MenuBarList(domain: domain) == nil)
        try write(["trackedApplications": "a format from the future"])
        #expect(MenuBarList(domain: domain) == nil)
        try write(list: ["one half of a pair"])
        #expect(MenuBarList(domain: domain) == nil)
    }

    @Test func puttingBackTakesOffAnAppThatWasNotListed() throws {
        try write(list: other)
        var list = try read()
        let original = list.original(of: app)
        #expect(original.isEmpty)
        list.allow(app, false)
        try list.save()
        #expect(try read().isAllowed(app) == false)
        list = try read()
        list.putBack(original, for: app)
        try list.save()
        #expect(try read().isAllowed(app) == nil)
        #expect(try read().original(of: "com.example.other") as NSArray == other as NSArray)
    }

    @Test func puttingBackKeepsWhatConsoleDoesNotKnow() throws {
        let mine: [Any] = [["bundle": ["_0": app]], ["isAllowed": true, "future": "kept"]]
        try write(list: other + mine)
        var list = try read()
        let original = list.original(of: app)
        list.allow(app, false)
        try list.save()
        list = try read()
        #expect(list.isAllowed(app) == false)
        #expect((list.original(of: app)[1] as? [String: Any])?["future"] as? String == "kept")
        list.putBack(original, for: app)
        try list.save()
        #expect(try read().original(of: app) as NSArray == mine as NSArray)
    }
}
