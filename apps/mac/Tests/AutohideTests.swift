import Foundation
import Testing

@testable import Hide

/// The menu bar and Dock switches, against a made-up setting so the real ones never move.
@MainActor
struct AutohideTests {
    private final class Mac: @unchecked Sendable {
        var isHidden = false
        var listens = true
    }

    private let mac = Mac()
    private let id = "test.\(UUID().uuidString)"

    private func autohide() -> Autohide {
        Autohide(
            id: id, icon: .layoutTop, title: "Test", detail: "", set: { [mac] in if mac.listens { mac.isHidden = $0 } },
            read: { [mac] in mac.isHidden })
    }
    private func settle(_ time: Duration = .milliseconds(100)) async { try? await Task.sleep(for: time) }
    /// Until it's done, since a click while it's busy is ignored.
    private func toggle(_ autohide: Autohide) async {
        autohide.card.toggle()
        await settle()
        for _ in 0..<100 where autohide.card.isBusy { await settle(.milliseconds(20)) }
    }
    private func cleanUp() { UserDefaults.standard.removeObject(forKey: "switch.\(id)") }

    @Test func hidesAndComesBack() async {
        defer { cleanUp() }
        let autohide = autohide()
        await toggle(autohide)
        #expect(mac.isHidden && autohide.card.isOn)
        await toggle(autohide)
        #expect(!mac.isHidden && !autohide.card.isOn)
    }

    @Test func saysWhenItDidNotStick() async {
        defer { cleanUp() }
        mac.listens = false
        let autohide = autohide()
        await toggle(autohide)
        #expect(!autohide.card.isOn)
        #expect(autohide.notices.count == 1)
    }

    @Test func followsSystemSettings() async {
        defer { cleanUp() }
        let autohide = autohide()
        mac.isHidden = true
        await autohide.refresh()
        await settle()
        #expect(autohide.card.isOn)
    }
}
