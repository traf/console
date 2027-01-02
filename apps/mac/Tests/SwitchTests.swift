import Foundation
import Testing

@testable import ConsoleKit

/// Every way a lasting setting can meet a restart. A "restart" is a second `Switch` with the same ID, which starts
/// from what the first one saved.
@MainActor
@Suite(.serialized)
struct SwitchTests {
    /// Stands in for macOS: a setting and a permission.
    final class Mac: @unchecked Sendable {
        var isSet = false
        var isAllowed = true
        var refuses = false
        var log: [String] = []
    }

    /// What macOS might throw, which is never shown as is.
    private struct Raw: LocalizedError { var errorDescription: String? { "The operation couldn’t be completed." } }

    private let mac = Mac()
    private let id = "test.\(UUID().uuidString)"

    private func launch(followsMac: Bool = false) -> Switch {
        let mac = mac
        let read: @MainActor () async -> Bool = { mac.isSet }
        return Switch(
            id: id,
            permission: Permission(
                name: "Test", granting: .switching(landsOnApp: false), pane: "", check: { mac.isAllowed }),
            turnOn: {
                mac.log.append("on")
                if !mac.isAllowed { throw Switch.PermissionNeeded() }
                if mac.refuses { throw Problem("Refused") }
                mac.isSet = true
            },
            turnOff: {
                mac.log.append("off")
                if !mac.isAllowed { throw Switch.PermissionNeeded() }
                if mac.refuses { throw Raw() }
                mac.isSet = false
            },
            abandon: { mac.log.append("abandon") },
            resume: {
                mac.log.append("resume")
                if !mac.isAllowed { throw Switch.PermissionNeeded() }
            },
            read: followsMac ? read : nil)
    }

    private func card(_ control: Switch) -> Card { control.card(glyph: .icon(.logo), title: "Test", detail: "") }
    private func toggle(_ control: Switch) async { card(control).toggle(); await settle() }
    private func settle(_ time: Duration = .milliseconds(100)) async { try? await Task.sleep(for: time) }
    private func cleanUp() { UserDefaults.standard.removeObject(forKey: "switch.\(id)") }

    @Test func staysOnAcrossRestarts() async {
        defer { cleanUp() }
        await toggle(launch())
        let restarted = launch()
        #expect(card(restarted).isOn)
        await settle()
        #expect(mac.log == ["on", "resume"])
    }

    @Test func startsOnUntilSwitchedOff() async {
        defer { cleanUp() }
        let make = { Switch(id: id, startsOn: true, turnOn: {}, turnOff: {}) }
        let first = make()
        #expect(first.isOn)
        await toggle(first)
        #expect(!first.isOn)
        #expect(!make().isOn)
    }

    @Test func staysOffAcrossRestarts() async {
        defer { cleanUp() }
        let first = launch()
        await toggle(first)
        await toggle(first)
        #expect(!card(launch()).isOn)
        #expect(!mac.isSet)
    }

    @Test func keepsWaitingAcrossRestartsAndFinishes() async {
        defer { cleanUp() }
        mac.isAllowed = false
        await toggle(launch())
        let restarted = launch()
        #expect(card(restarted).isOn)
        #expect(!restarted.isOn)
        #expect(restarted.notices.first?.fix?.title == "Show steps")
        mac.isAllowed = true
        await settle(.milliseconds(1400))
        #expect(restarted.isOn)
        #expect(mac.isSet)
        #expect(restarted.notices.isEmpty)
    }

    @Test func allowedAlreadySkipsTheGuide() async {
        defer { cleanUp() }
        mac.isAllowed = false
        let control = launch()
        await toggle(control)
        await toggle(control)
        mac.isAllowed = true
        await toggle(control)
        #expect(control.isOn)
        #expect(control.notices.isEmpty)
    }

    /// Access taken away while it's on: switching off asks for it and then finishes, instead of getting stuck.
    @Test func switchingOffAsksWhenAccessIsGone() async {
        defer { cleanUp() }
        let control = launch()
        await toggle(control)
        mac.isAllowed = false
        await toggle(control)
        #expect(card(control).isOn)
        #expect(control.notices.first?.fix != nil)
        mac.isAllowed = true
        await settle(.milliseconds(1400))
        #expect(!control.isOn)
        #expect(!mac.isSet)
        #expect(control.notices.isEmpty)
    }

    /// At launch it picks up without dialogs, offering the permission in the notice.
    @Test func launchingWithoutAccessOffersIt() async {
        defer { cleanUp() }
        await toggle(launch())
        mac.isAllowed = false
        let restarted = launch()
        await settle()
        #expect(restarted.isOn)
        #expect(restarted.notices.first?.fix != nil)
        mac.isAllowed = true
        await settle(.milliseconds(1400))
        #expect(restarted.notices.isEmpty)
        #expect(mac.log.filter { $0 == "resume" }.count == 2)
    }

    @Test func pickingAsksInsideConsole() {
        var asked = 0
        let permission = Permission.picking(name: "settings access", check: { false }, ask: { asked += 1 })
        permission.request()
        #expect(asked == 1)
        let notice = PermissionRequest(permission).notice {}
        #expect(notice.text == "Needs settings access")
        #expect(notice.fix?.title == "Allow")
    }

    @Test func switchingOffStopsWaiting() async {
        defer { cleanUp() }
        mac.isAllowed = false
        let control = launch()
        await toggle(control)
        await toggle(control)
        #expect(!card(control).isOn)
        #expect(mac.log.last == "abandon")
        mac.isAllowed = true
        await settle(.milliseconds(1400))
        #expect(!mac.isSet)
        #expect(!card(launch()).isOn)
    }

    @Test func failingLeavesItAsItWas() async {
        defer { cleanUp() }
        mac.refuses = true
        let control = launch()
        await toggle(control)
        #expect(!card(control).isOn)
        #expect(control.notices.first?.text == "Refused")
        mac.refuses = false
        await toggle(control)
        #expect(control.isOn)
        #expect(control.notices.isEmpty)
        mac.refuses = true
        await toggle(control)
        #expect(card(control).isOn)
        #expect(control.notices.first?.text == "That didn’t work. Try again")
    }

    @Test func followsChangesMadeElsewhere() async {
        defer { cleanUp() }
        let control = launch(followsMac: true)
        mac.isSet = true
        await control.refresh()
        await settle()
        #expect(control.isOn)
        #expect(card(launch(followsMac: true)).isOn)
    }

    /// macOS answers what was true before the click, after it.
    @Test func clickingBeatsAnOlderAnswer() async {
        defer { cleanUp() }
        let (answers, answer) = AsyncStream.makeStream(of: Bool.self)
        let control = Switch(
            id: id, turnOn: {}, turnOff: {},
            read: {
                for await answer in answers { return answer }
                return false
            })
        let refresh = Task { await control.refresh() }
        await settle()
        await toggle(control)
        answer.yield(false)
        await refresh.value
        #expect(control.isOn)
    }

    @Test func waitingIsNotMistakenForOff() async {
        defer { cleanUp() }
        mac.isAllowed = false
        let control = launch(followsMac: true)
        await toggle(control)
        await control.refresh()
        await settle()
        #expect(card(control).isOn)
    }
}
