import AVFoundation
import AppKit
import Testing

@testable import ConsoleKit
@testable import Tools

/// The mirror with a made-up camera, and what turns the flashlight off. The real camera and screen are never touched.
@MainActor
struct ToolsTests {
    private actor FakeFeed: Feed {
        @MainActor var isAvailable = true
        private(set) var isRunning = false
        private(set) var starts = 0
        private(set) var preparations = 0
        private(set) var fail: (@MainActor @Sendable (any Error) -> Void)?
        /// How many starts fail before one works.
        private let failures: Int
        init(failures: Int = 0) { self.failures = failures }

        nonisolated func start(
            _ session: AVCaptureSession, failed: @escaping @MainActor @Sendable (any Error) -> Void
        ) async throws {
            try await start(failed: failed)
        }

        private func start(failed: @escaping @MainActor @Sendable (any Error) -> Void) async throws {
            starts += 1
            try await Task.sleep(for: .milliseconds(40))
            if starts <= failures { throw Problem("Unplugged") }
            isRunning = true
            fail = failed
        }
        func prepare() { preparations += 1 }
        @MainActor var onStop: (@MainActor @Sendable () -> Void)?
        nonisolated func stop(_ session: AVCaptureSession) async {
            await stop()
            await onStop?()
        }
        private func stop() { isRunning = false }
    }

    private func tools(_ feed: FakeFeed, isAllowed: Bool = true) -> Tools {
        Tools(
            feed: feed, permission: .picking(name: "Camera", check: { isAllowed }, ask: {}),
            brightness: Brightness(screens: .init(read: { _ in nil }, write: { _, _ in true })))
    }

    private func wait(until isDone: () async -> Bool) async {
        for _ in 0..<200 where await !isDone() { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test func getsReadyWithoutTurningTheCameraOn() async {
        let feed = FakeFeed(), tools = tools(feed)
        tools.panelDidOpen()
        await wait { await feed.preparations == 1 }
        #expect(await feed.preparations == 1)
        #expect(await feed.starts == 0)
    }

    @Test func opensBeforeTheCameraHasAPicture() async throws {
        let tools = tools(FakeFeed())
        let video = try #require(tools.cards.first?.video)
        tools.cards[0].toggle()
        await wait { video.isOpen }
        #expect(!video.isLive)
        #expect(!tools.isIdle)
        await wait { video.isLive }
        #expect(video.isLive)
    }

    @Test func staysOnUntilItIsOutOfSight() async throws {
        let feed = FakeFeed(), tools = tools(feed)
        let video = try #require(tools.cards.first?.video)
        tools.cards[0].toggle()
        await wait { video.isLive }
        tools.cards[0].toggle()
        #expect(!video.isOpen)
        #expect(await feed.isRunning)
        video.end()
        await wait { await !feed.isRunning }
        #expect(await !feed.isRunning)
        #expect(!video.isLive)
    }

    @Test func reopeningOnTheWayBackKeepsItOn() async throws {
        let feed = FakeFeed(), tools = tools(feed)
        let video = try #require(tools.cards.first?.video)
        for _ in 0..<3 {
            let wasOpen = video.isOpen
            tools.cards[0].toggle()
            await wait { video.isOpen != wasOpen }
        }
        await wait { video.isLive }
        #expect(video.isOpen)
        #expect(await feed.isRunning)
    }

    @Test func everyOpeningGetsANewSession() async throws {
        let feed = FakeFeed(), tools = tools(feed)
        let video = try #require(tools.cards.first?.video)
        var sessions: [AVCaptureSession] = []
        for _ in 0..<3 {
            tools.cards[0].toggle()
            await wait { video.isLive }
            let layer = try #require(video.layer)
            sessions.append(try #require(layer.session))
            tools.cards[0].toggle()
            video.end()
            #expect(video.layer == nil)
            await wait { await !feed.isRunning }
        }
        #expect(Set(sessions.map(ObjectIdentifier.init)).count == 3)
    }

    @Test func closesAndSaysSoWhenItCannotStart() async throws {
        let tools = tools(FakeFeed(failures: .max))
        let video = try #require(tools.cards.first?.video)
        tools.cards[0].toggle()
        await wait { !tools.notices.isEmpty }
        #expect(!video.isOpen)
        #expect(tools.notices.map(\.text) == ["The camera stopped. Try again"])
    }

    @Test func triesAgainWithANewSessionWhenItCannotStart() async throws {
        let feed = FakeFeed(failures: Mirror.retries), tools = tools(feed)
        let video = try #require(tools.cards.first?.video)
        tools.cards[0].toggle()
        await wait { video.isOpen }
        let first = try #require(video.layer?.session)
        await wait { video.isLive }
        #expect(video.isLive)
        #expect(tools.notices.isEmpty)
        #expect(video.layer?.session !== first)
        #expect(await feed.starts == Mirror.retries + 1)
    }

    @Test func staysClosedWhenClosedBetweenTries() async throws {
        let feed = FakeFeed(failures: .max), tools = tools(feed)
        let video = try #require(tools.cards.first?.video)
        // The moment the first try has failed, however busy the Mac is.
        feed.onStop = { video.end() }
        tools.cards[0].toggle()
        await wait { await feed.starts == 1 && !video.isOpen }
        try await Task.sleep(for: .milliseconds(400))
        #expect(await feed.starts == 1)
        #expect(tools.notices.isEmpty)
    }

    @Test func waitsForACameraThatTurnsUpLate() async throws {
        let feed = FakeFeed(), tools = tools(feed)
        let video = try #require(tools.cards.first?.video)
        feed.isAvailable = false
        tools.cards[0].toggle()
        try await Task.sleep(for: .milliseconds(200))
        feed.isAvailable = true
        await wait { video.isLive }
        #expect(video.isLive)
        #expect(tools.notices.isEmpty)
    }

    @Test func carriesOnWhenTheCameraFailsLater() async throws {
        let feed = FakeFeed(), tools = tools(feed)
        let video = try #require(tools.cards.first?.video)
        tools.cards[0].toggle()
        await wait { video.isLive }
        await feed.fail?(Problem("Unplugged"))
        await wait { await feed.starts == 2 }
        await wait { video.isLive }
        #expect(video.isLive)
        #expect(tools.notices.isEmpty)
    }

    @Test func staysShutWithoutACamera() async {
        let feed = FakeFeed(), tools = tools(feed)
        feed.isAvailable = false
        tools.cards[0].toggle()
        await wait { !tools.notices.isEmpty }
        #expect(tools.notices.map(\.text) == ["No camera found"])
        #expect(tools.isIdle)
    }

    @Test func asksFirstAndCanBeCalledOff() async throws {
        let feed = FakeFeed(), tools = tools(feed, isAllowed: false)
        tools.cards[0].toggle()
        #expect(tools.cards[0].isOn)
        #expect(tools.notices.map(\.text) == ["Needs Camera"])
        tools.cards[0].toggle()
        #expect(!tools.cards[0].isOn)
        #expect(await feed.starts == 0)
    }

    @MainActor private final class FakeScreens {
        var levels: [String: Float] = ["Desk": 0.4]
        var isAsleep = false
    }

    @Test func brightnessComesBackEvenAfterACrash() {
        let id = "ToolsTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: id)!
        defer { defaults.removePersistentDomain(forName: id) }
        let desk = FakeScreens()
        let screens = Brightness.Screens(
            read: { desk.levels[$0] },
            write: { screen, level in
                guard !desk.isAsleep, desk.levels[screen] != nil else { return false }
                desk.levels[screen] = level
                return true
            })
        let first = Brightness(screens: screens, defaults: defaults)
        first.restore()
        #expect(desk.levels == ["Desk": 0.4])
        first.raise("Desk")
        #expect(desk.levels == ["Desk": 1])
        // Another start of Console, without the first one letting go, and a first try that doesn't work.
        let second = Brightness(screens: screens, defaults: defaults)
        desk.isAsleep = true
        second.restore()
        #expect(desk.levels == ["Desk": 1])
        desk.isAsleep = false
        second.restore()
        #expect(desk.levels == ["Desk": 0.4])
        // Once it's back, a change of the user's own stays.
        desk.levels["Desk"] = 0.8
        second.restore()
        second.raise("Unknown")
        second.restore()
        #expect(desk.levels == ["Desk": 0.8])
    }

    @Test func anythingTurnsTheFlashlightOff() {
        for event: NSEvent.EventType in [.keyDown, .leftMouseDown, .rightMouseDown, .scrollWheel, .flagsChanged] {
            #expect(wakes([(event, 0, 1)]))
        }
        #expect(!wakes([(.mouseMoved, 2, 1)]))
        #expect(wakes([(.mouseMoved, 4, 1)]))
    }

    @Test func theClickThatTurnsTheFlashlightOnDoesNotTurnItOff() {
        // Movement counts from where the pointer came to rest.
        let settling: [(NSEvent.EventType, CGFloat, TimeInterval)] = [
            (.mouseMoved, 40, 0.2), (.leftMouseDown, 40, 0.3), (.mouseMoved, 42, 1), (.leftMouseUp, 42, 1),
        ]
        #expect(!wakes(settling))
        #expect(wakes(settling + [(.mouseMoved, 60, 1)]))
        #expect(wakes([(.keyDown, 0, 0.1)]))
    }

    /// Whether any of these turns it off: what happened, how far right the pointer was, and when.
    private func wakes(_ events: [(NSEvent.EventType, CGFloat, TimeInterval)]) -> Bool {
        var waking = Waking(pointer: .zero)
        return events.contains { waking.wakes($0.0, at: CGPoint(x: $0.1, y: 0), after: $0.2) }
    }
}
