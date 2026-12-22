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

        func prepare() async throws -> Bool { true }
        func start() async throws { isRunning = true }
        func stop() async throws {
            guard isReachable else { throw Problem("Stim+ didn’t answer") }
            isRunning = false
        }
    }

    final class Power {
        var held: Set<IOPMAssertionID> = []
        var next: IOPMAssertionID = 1
        var sleepDisabled = false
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
            isSleepDisabled: { power.sleepDisabled })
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
