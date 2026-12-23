import ConsoleKit
import Testing

@testable import Console

/// What other apps get when they ask Console to flip a switch. Uses a made-up switch, never a real one.
@Suite(.serialized) @MainActor
final class ScriptingTests {
    private final class Lamp: Utility {
        let name = "Room", icon = Icon.zap
        var isOn = false, isBusy = false, refuses = false, refreshes = 0
        var holder: String?
        var notices: [Notice] = []
        var cards: [Card] {
            var card = Card(
                icon: .zap, title: "Lamp", detail: "Light the room", isOn: isOn || holder != nil, isBusy: isBusy
            ) { [self] in if holder == nil { Task { await flip() } } }
            card.holder = holder
            return [card]
        }
        func refresh() async { refreshes += 1 }

        private func flip() async {
            isBusy = true
            try? await Task.sleep(for: .milliseconds(200))
            if refuses { notices = [Notice("The bulb is out")] } else { isOn.toggle() }
            isBusy = false
        }
    }

    private let lamp = Lamp()
    init() { Scripting.utilities = [lamp] }

    @Test func answersOnceTheSwitchHasMoved() async throws {
        #expect(try await Scripting.toggle("Lamp") == "Lamp enabled")
        #expect(try await Scripting.toggle("Lamp") == "Lamp disabled")
        #expect(lamp.refreshes == 2)
    }

    @Test func saysWhatIsHiddenOrVisible() {
        #expect(Scripting.outcome("Stim+", isOn: true) == "Stim+ enabled")
        #expect(Scripting.outcome("Hide Dock", isOn: true) == "Dock is hidden")
        #expect(Scripting.outcome("Hide menu bar", isOn: false) == "Menu bar is visible")
        #expect(Scripting.outcome("Hide desktop items", isOn: true) == "Desktop items are hidden")
        #expect(Scripting.outcome("Mirror", isOn: true, isVideo: true) == "Mirror is open")
    }

    @Test func saysWhichOtherAppHasItOn() async throws {
        lamp.holder = "Dia"
        lamp.notices = [Notice("Dia is lighting the room")]
        #expect(try await Scripting.toggle("Lamp") == "Lamp enabled by Dia")
    }

    @Test func saysWhatWentWrongEveryTime() async {
        lamp.refuses = true
        for _ in 0..<2 {
            let problem = await #expect(throws: Problem.self) { try await Scripting.toggle("Lamp") }
            #expect(problem?.localizedDescription == "The bulb is out")
        }
    }

    @Test func refusesWhatItDoesNotKnow() async {
        await #expect(throws: Problem.self) { try await Scripting.toggle("Fan") }
        #expect(!lamp.isOn)
    }
}
