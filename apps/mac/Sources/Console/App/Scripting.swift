import AppKit
import ConsoleKit

/// What other apps can ask of Console through AppleScript, such as the Raycast extension: flip a switch. `Console.sdef`
/// holds the word for it. macOS asks the user before it lets an app do that.
@MainActor
enum Scripting {
    /// Set at launch.
    static var utilities: [any Utility] = []

    /// Flips a switch as a click on its card would, waits for it to finish, and says how it is now. Throws what
    /// Console would show under the card: a problem, or a permission it needs.
    static func toggle(_ title: String) async throws -> String {
        try await turn(title, on: nil, among: utilities)
    }

    /// The same, but only if it isn't `on` already, so asking twice doesn't undo it.
    static func turn(_ title: String, on: Bool?, among utilities: [any Utility]) async throws -> String {
        guard let utility = utilities.first(where: { find(title, in: $0) != nil }) else {
            throw Problem("Console has no switch called \(title)")
        }
        // The panel may be closed, so its cards can be behind.
        await utility.refresh()
        let card = await settled(title, in: utility)
        if let on, on == card?.isOn { return outcome(title, isOn: on) }
        let before = Set(utility.notices.map(\.text))
        card?.toggle()
        // The change starts in a task of its own, so it isn't busy yet.
        try await Task.sleep(for: step)
        let after = await settled(title, in: utility)
        let isOn = after?.isOn == true
        // On because of another app isn't a problem, it's just not Console's to turn off.
        if let holder = after?.holder { return "\(outcome(title, isOn: isOn)) by \(holder)" }
        // A new notice is about this change. An old one is only when nothing changed, and the latest comes last.
        let notices = utility.notices.map(\.text)
        if let notice = notices.first(where: { !before.contains($0) }) ?? (isOn == card?.isOn ? notices.last : nil) {
            throw Problem(notice)
        }
        return outcome(title, isOn: isOn, isVideo: after?.video != nil)
    }

    /// `Mirror is open`, since live video isn't something to enable. `Stim enabled`, but `Dock is hidden` for `Hide Dock`, since "Hide Dock enabled" takes a second read.
    static func outcome(_ title: String, isOn: Bool, isVideo: Bool = false) -> String {
        if isVideo { return "\(title) is \(isOn ? "open" : "closed")" }
        let hide = "Hide "
        guard title.hasPrefix(hide) else { return "\(title) \(isOn ? "enabled" : "disabled")" }
        let name = title.dropFirst(hide.count)
        return name.prefix(1).uppercased() + name.dropFirst() + (name.hasSuffix("s") ? " are " : " is ")
            + (isOn ? "hidden" : "visible")
    }

    private static let step = Duration.milliseconds(50)

    private static func find(_ title: String, in utility: any Utility) -> Card? {
        utility.cards.first { $0.title == title }
    }

    /// The switch once it's done changing, or after eight seconds, well within how long AppleScript waits.
    private static func settled(_ title: String, in utility: any Utility) async -> Card? {
        for _ in 0..<160 where find(title, in: utility)?.isBusy == true { try? await Task.sleep(for: step) }
        return find(title, in: utility)
    }
}

@objc(ToggleSwitch) private final class ToggleSwitch: NSScriptCommand {
    /// Runs on the main thread. The script waits until it's resumed.
    override func performDefaultImplementation() -> Any? {
        let title = directParameter as? String ?? ""
        nonisolated(unsafe) let command = self
        suspendExecution()
        Task { @MainActor in
            do {
                command.resumeExecution(withResult: try await Scripting.toggle(title))
            } catch {
                command.scriptErrorNumber = errAEEventFailed
                command.scriptErrorString = Problem.text(for: error, or: "That didn’t work. Try again")
                command.resumeExecution(withResult: nil)
            }
        }
        return nil
    }
}
