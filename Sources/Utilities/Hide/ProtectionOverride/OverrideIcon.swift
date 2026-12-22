import ConsoleKit
import Foundation

/// The fallback menu bar icon AXVisualSupportAgent shows for Protection Override once Live Activities are
/// hidden. It goes away when its status item is marked invisible and Control Center's "Allow in the Menu Bar"
/// list marks the agent not allowed. Both originals are saved first and put back on restore.
enum OverrideIcon {
    private static let agent = "com.apple.accessibility.AXVisualSupportAgent"
    private static let visibleKey = "NSStatusItem VisibleCC Item-0"
    /// The icon's visibility is kept for this Mac and for every Mac on the account; macOS uses either, so both are
    /// hidden, and both originals saved.
    private enum Scope: CaseIterable {
        case thisMac, everyMac
        var arguments: [String] { self == .thisMac ? ["-currentHost"] : [] }
        var saved: String {
            self == .thisMac
                ? "hide.protectionOverride.originalVisible" : "hide.protectionOverride.originalVisibleAnyHost"
        }
    }
    private static let savedTracked = "hide.protectionOverride.originalTracked"

    private static var controlCenter: String {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(
                "Library/Group Containers/group.com.apple.controlcenter/Library/Preferences/group.com.apple.controlcenter"
            )
            .path
    }

    /// Hides the icon. `flip` briefly allows then disallows it while MenuBarAgent runs, which it treats as the
    /// user removing the icon, so a showing icon disappears without restarting the menu bar.
    static func hide(flip: Bool) throws {
        // Everything that can fail is checked before anything changes, so a refusal leaves nothing half done.
        guard SettingsAccess.canReadControlCenter, var list = MenuBarList(domain: controlCenter) else {
            Log.settings.error("icon: can't read Control Center (readable \(SettingsAccess.canReadControlCenter))")
            throw Problem("Needs settings access")
        }
        for scope in Scope.allCases {
            let visible = visible(scope)
            guard visible != "0" else { continue }
            if UserDefaults.standard.object(forKey: scope.saved) == nil {
                UserDefaults.standard.set(visible.isEmpty ? "missing" : visible, forKey: scope.saved)
            }
            guard Defaults.run(scope.arguments + ["write", agent, visibleKey, "-bool", "false"]) != nil else {
                throw Problem("Couldn’t hide the icon. Try again")
            }
        }
        if UserDefaults.standard.object(forKey: savedTracked) == nil {
            UserDefaults.standard.set(list.original(of: agent), forKey: savedTracked)
        }
        if flip {
            list.allow(agent, true)
            try list.save()
            Thread.sleep(forTimeInterval: 1.5)
        } else if list.isAllowed(agent) == false {
            // Already hidden: rewriting Control Center's settings every check would be needless work.
            return
        }
        list.allow(agent, false)
        try list.save()
    }

    /// Whether the icon's status item is set invisible, by Console or anything else.
    static var isHidden: Bool { visible(.thisMac) == "0" }

    private static func visible(_ scope: Scope) -> String {
        String(decoding: Defaults.run(scope.arguments + ["read", agent, visibleKey]) ?? Data(), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Puts back the saved originals and restarts MenuBarAgent so it reads them. When Console saved nothing (the
    /// icon was hidden some other way), it returns both to macOS's defaults: visible, and allowed in the menu bar.
    static func restore() throws {
        let defaults = UserDefaults.standard
        if let pair = defaults.array(forKey: savedTracked) {
            guard SettingsAccess.canReadControlCenter, var list = MenuBarList(domain: controlCenter) else {
                throw Problem("Needs settings access")
            }
            list.putBack(pair, for: agent)
            try list.save()
        } else if SettingsAccess.canReadControlCenter, var list = MenuBarList(domain: controlCenter),
            !list.original(of: agent).isEmpty
        {
            list.allow(agent, true)
            try list.save()
        }
        for scope in Scope.allCases {
            if let visible = defaults.string(forKey: scope.saved) {
                let arguments =
                    visible == "missing"
                    ? ["delete", agent, visibleKey]
                    : ["write", agent, visibleKey, "-bool", visible == "1" ? "true" : "false"]
                Defaults.run(scope.arguments + arguments)
                guard self.visible(scope) == (visible == "missing" ? "" : visible) else {
                    throw Problem("Couldn’t show the icon. Try again")
                }
            } else if scope == .thisMac, isHidden {
                Defaults.run(scope.arguments + ["delete", agent, visibleKey])
                guard !isHidden else { throw Problem("Couldn’t show the icon. Try again") }
            }
        }
        defaults.removeObject(forKey: savedTracked)
        for scope in Scope.allCases { defaults.removeObject(forKey: scope.saved) }
        Command.run("/usr/bin/killall", ["MenuBarAgent"])
    }
}
