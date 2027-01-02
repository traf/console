import ConsoleKit
import Foundation
import IOKit.pwr_mgt
import Testing

@testable import Stim

/// Stim's sessions with a stand-in helper and stand-in power manager: what's held, what the cards say, and that sleep
/// always comes back.
@MainActor
struct StimTests {
    final class Helper: StimPlusConnection {
        var onDisconnect: (() -> Void)?
        let permission = Permission.picking(name: "test", check: { true }, ask: {})
        var isRunning = false
        var isReachable = true
        var starts = true

        func prepare() async throws -> Bool { true }
        func start() async throws {
            guard starts else { throw Problem("Stim+ was updating. Try again") }
            isRunning = true
        }
        func stop() async throws {
            guard isReachable else { throw Problem("Stim+ didn’t answer") }
            isRunning = false
        }
    }

    final class Power {
        var held: Set<IOPMAssertionID> = []
        var next: IOPMAssertionID = 1
        var sleepDisabled = false
        var isClosed = false
        var sleeps = 0
    }

    private let helper = Helper()
    private let power = Power()

    private func stim() -> Stim {
        let power = power
        return Stim(
            helper: helper,
            createAssertion: { _ in
                power.next += 1
                power.held.insert(power.next)
                return power.next
            },
            releaseAssertion: { power.held.remove($0) },
            isSleepDisabled: { power.sleepDisabled },
            lidWantsSleep: { power.isClosed },
            sleepMac: { power.sleeps += 1 },
            lidDelay: .milliseconds(50))
    }

    private func cards(_ stim: Stim) -> [Bool] { stim.cards.map(\.isOn) }

    @Test func stimPlusIncludesStim() async {
        let stim = stim()
        await stim.select(.plus)
        #expect(cards(stim) == [true, true])
        #expect(power.held.count == 2)
        #expect(helper.isRunning)
    }

    /// Switching Stim+ off lets the lid sleep again but keeps the Mac awake with it open, without a gap.
    @Test func stimPlusOffKeepsStim() async {
        let stim = stim()
        await stim.select(.plus)
        let held = power.held
        await stim.select(.stim)
        #expect(cards(stim) == [true, false])
        #expect(!helper.isRunning)
        #expect(power.held == held)
    }

    /// Stim keeps holding throughout, and the card says what went wrong.
    @Test func stimPlusThatWontStartLeavesStimOn() async {
        let stim = stim()
        await stim.select(.stim)
        let held = power.held
        helper.starts = false
        await stim.select(.plus)
        #expect(cards(stim) == [true, false])
        #expect(power.held == held)
        #expect(stim.notices.map(\.text) == ["Stim+ was updating. Try again"])
    }

    @Test func stimPlusThatWontStartLeavesNothingOnByItself() async {
        let stim = stim()
        helper.starts = false
        await stim.select(.plus)
        #expect(cards(stim) == [false, false])
        #expect(power.held.isEmpty)
    }

    /// Off from a phone, with the Mac closed: macOS won't look at the lid again by itself.
    @Test(arguments: [Stim.Mode.stim, .off]) func stimPlusOffSleepsAClosedMac(next: Stim.Mode) async throws {
        let stim = stim()
        await stim.select(.plus)
        power.isClosed = true
        await stim.select(next)
        #expect(power.sleeps == 0)
        for _ in 0..<200 where power.sleeps == 0 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(power.sleeps == 1)
        #expect(stim.mode == next)
    }

    @Test func anOpenMacStaysAwakeAfterStimPlus() async throws {
        let stim = stim()
        await stim.select(.plus)
        await stim.select(.stim)
        try await Task.sleep(for: .milliseconds(300))
        #expect(power.sleeps == 0)
    }

    @Test func stimPlusBackOnKeepsAClosedMacAwake() async throws {
        let stim = stim()
        await stim.select(.plus)
        power.isClosed = true
        await stim.select(.stim)
        await stim.select(.plus)
        try await Task.sleep(for: .milliseconds(300))
        #expect(power.sleeps == 0)
    }

    /// Another app keeping it awake with the lid closed still gets to.
    @Test func sleepTurnedOffElsewhereIsRespected() async throws {
        let stim = stim()
        await stim.select(.plus)
        (power.isClosed, power.sleepDisabled) = (true, true)
        await stim.select(.off)
        try await Task.sleep(for: .milliseconds(300))
        #expect(power.sleeps == 0)
    }

    @Test func stimOffEndsBoth() async {
        let stim = stim()
        await stim.select(.plus)
        await stim.select(.off)
        #expect(cards(stim) == [false, false])
        #expect(power.held.isEmpty)
        #expect(!helper.isRunning)
    }

    /// The helper can't be reached, but the power manager says sleep is back on: that's all that matters.
    @Test func unreachableHelperWithSleepBackOnStillStops() async throws {
        let stim = stim()
        await stim.select(.plus)
        helper.isReachable = false
        await stim.select(.off)
        #expect(cards(stim) == [false, false])
        try await stim.shutdown()
    }

    /// Sleep is still off and the helper can't say otherwise: Stim+ stays on and quitting waits.
    @Test func sleepStillOffKeepsStimPlusOn() async {
        let stim = stim()
        await stim.select(.plus)
        helper.isReachable = false
        power.sleepDisabled = true
        await stim.select(.off)
        #expect(cards(stim) == [true, true])
        await #expect(throws: (any Error).self) { try await stim.shutdown() }
    }

    /// An update restarts Console; Stim is on again after it, with the same time left.
    @Test func stimResumesAfterAnUpdate() async throws {
        let before = stim()
        #expect(before.resumption == nil)
        await before.select(.stim, for: .seconds(600))
        let value = try #require(before.resumption)
        try await before.shutdown()
        #expect(power.held.isEmpty)

        let after = stim()
        after.resume(value)
        try await Task.sleep(for: .milliseconds(100))
        #expect(cards(after) == [true, false])
        let left = try #require(after.endsAt).timeIntervalSinceNow
        #expect(left > 590 && left <= 600)
    }

    /// Stim+ is a system setting, so an update never turns it on: Stim stays on, and says so.
    @Test func stimPlusResumesAsStim() async throws {
        let before = stim()
        await before.select(.plus)
        let value = try #require(before.resumption)
        try await before.shutdown()

        let after = stim()
        after.resume(value)
        try await Task.sleep(for: .milliseconds(100))
        #expect(cards(after) == [true, false])
        #expect(!helper.isRunning)
        #expect(after.notices.contains { $0.text == "Stim+ turned off to update. Switch it back on" })
    }

    @Test func sessionsThatEndedDontResume() async throws {
        let stim = stim()
        stim.resume("stim@1000")
        stim.resume("nonsense")
        try await Task.sleep(for: .milliseconds(100))
        #expect(cards(stim) == [false, false])
    }

    @Test func menuBarShowsWhatsOn() async {
        let stim = stim()
        #expect(stim.status == nil)
        await stim.select(.stim)
        #expect(stim.status?.icon == .zap)
        await stim.select(.plus)
        #expect(stim.status?.icon == .lightning)
        await stim.select(.off)
        #expect(stim.status == nil)
    }

    @Test func timedSessionsEndByThemselves() async throws {
        let stim = stim()
        await stim.select(.plus, for: .milliseconds(200))
        #expect(cards(stim) == [true, true])
        #expect(stim.endsAt != nil)
        try await Task.sleep(for: .milliseconds(500))
        #expect(cards(stim) == [false, false])
        #expect(power.held.isEmpty)
        #expect(stim.endsAt == nil)
    }

    @Test func untilTurnedOffCancelsTheTimer() async throws {
        let stim = stim()
        await stim.select(.stim, for: .milliseconds(200))
        stim.keepOn()
        try await Task.sleep(for: .milliseconds(500))
        #expect(cards(stim) == [true, false])
    }

    /// The helper ending on its own leaves Stim on and holding, not a card that's on with nothing behind it.
    @Test func helperEndingKeepsStim() async {
        let stim = stim()
        await stim.select(.plus)
        helper.onDisconnect?()
        #expect(cards(stim) == [true, false])
        #expect(power.held.count == 2)
        #expect(stim.notices.contains { $0.text == "Stim+ stopped unexpectedly. Stim is still on" })
    }
}
