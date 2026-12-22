import ConsoleKit
import Foundation
import Observation

/// A hideable thing that is just preferences: write the settings, restart what reads them, and on the way
/// back restore exactly what was there. Originals are saved before the first change, so a tweak never forgets
/// the user's own setting, even across launches. The card follows macOS: settings already written by Terminal
/// or another app show as on, and switching that off returns them to macOS's defaults.
@MainActor @Observable
final class Tweak: Element {
    private let id: String
    private let icon: Icon
    private let title: String
    /// What it hides, as a short plural ("Icons & widgets"); the card turns it into its detail.
    private let hides: String
    private let settings: [Setting]
    /// Processes that only read these settings at launch, restarted after a change (macOS relaunches them).
    private let restart: [String]

    @ObservationIgnored private lazy var control = Switch(
        id: id, turnOn: { [unowned self] in try await set(true) }, turnOff: { [unowned self] in try await set(false) },
        read: { [settings] in
            await Task.detached { settings.allSatisfy { $0.read() == $0.value.printed } }.value
        })

    init(id: String, icon: Icon, title: String, hides: String, settings: [Setting], restart: [String] = []) {
        self.id = id
        self.icon = icon
        self.title = title
        self.hides = hides
        self.settings = settings
        self.restart = restart
    }

    var card: Card {
        control.card(glyph: .icon(icon), title: title, detail: Hidden.detail(hides))
    }

    var notices: [Notice] { control.notices }
    func refresh() { control.refresh() }

    private func set(_ on: Bool) async throws {
        let saved = savedOriginals
        let (originals, ok) = await Task.detached { [settings, restart] () -> ([String: String], Bool) in
            var originals = saved
            var ok = true
            for setting in settings {
                let name = "\(setting.domain) \(setting.key)"
                if on {
                    // Already set, by an earlier try that failed halfway: what was saved then is the original.
                    let current = setting.read()
                    if current != setting.value.printed || originals[name] == nil {
                        originals[name] = current ?? Self.missing
                    }
                    ok = setting.apply() && ok
                } else {
                    // Turned on outside Console, nothing was saved: go back to macOS's default.
                    let original = originals[name] ?? Self.missing
                    ok = setting.restore(original == Self.missing ? nil : original) && ok
                }
            }
            for process in restart { Command.run("/usr/bin/killall", [process]) }
            return (originals, ok)
        }.value
        // Originals are kept only while the tweak is on; once restored they're stale. Saved even when a write
        // fails, so what did change can still be put back.
        UserDefaults.standard.set(on || !ok ? originals : nil, forKey: "hide.\(id).originals")
        guard ok else { throw Problem("That didn’t stick. Try again") }
    }

    private var savedOriginals: [String: String] {
        UserDefaults.standard.dictionary(forKey: "hide.\(id).originals") as? [String: String] ?? [:]
    }

    /// Stands in for "the key wasn't set", which restores by deleting it.
    nonisolated private static let missing = "\u{0}missing"
}

extension Tweak {
    /// Desktop icons and widgets, for a clean desktop on screen shares and recordings.
    static var desktop: Tweak {
        Tweak(
            id: "desktop", icon: .wallpaper, title: "Desktop", hides: "Icons & widgets",
            settings: [
                Setting(domain: "com.apple.finder", key: "CreateDesktop", value: .bool(false)),
                Setting(domain: "com.apple.WindowManager", key: "StandardHideWidgets", value: .bool(true)),
                Setting(domain: "com.apple.WindowManager", key: "StageManagerHideWidgets", value: .bool(true)),
            ],
            restart: ["Finder"])
    }
}
