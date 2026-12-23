import ConsoleKit
import Foundation

/// Control Center's "Allow in the Menu Bar" list: which apps may show an icon. Every app's entry is kept as it was,
/// including anything Console doesn't know about.
struct MenuBarList {
    private static let key = "trackedApplications"
    private let domain: String
    /// Stored flat: an app, its settings, the next app, its settings.
    private var entries: [(app: Any, settings: Any)] = []

    /// Reads the list, or nil when it can't be read, so a failed read is never written back over the user's list.
    init?(domain: String) {
        self.domain = domain
        CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        // Settings that can't be read look empty, so having none at all means no access.
        guard
            let all = CFPreferencesCopyMultiple(
                nil, domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String: Any],
            !all.isEmpty
        else { return nil }
        guard let stored = all[Self.key] else { return }
        guard let data = stored as? Data,
            let flat = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [Any],
            flat.count.isMultiple(of: 2)
        else { return nil }
        entries = stride(from: 0, to: flat.count, by: 2).map { (flat[$0], flat[$0 + 1]) }
    }

    private func index(of app: String) -> Int? {
        entries.firstIndex { entry in
            let owner = (entry.app as? [String: Any])?["bundle"] as? [String: Any]
            return owner?["_0"] as? String == app
        }
    }

    /// Whether the app may show its icon; nil when it isn't listed.
    func isAllowed(_ app: String) -> Bool? {
        index(of: app).flatMap { (entries[$0].settings as? [String: Any])?["isAllowed"] as? Bool }
    }

    mutating func allow(_ app: String, _ isAllowed: Bool) {
        if let index = index(of: app), var settings = entries[index].settings as? [String: Any] {
            settings["isAllowed"] = isAllowed
            entries[index].settings = settings
        } else {
            let owner: [String: Any] = ["bundle": ["_0": app]]
            let settings: [String: Any] = ["isAllowed": isAllowed, "location": owner, "menuItemLocations": [owner]]
            entries.insert((owner, settings), at: 0)
        }
    }

    /// The app's entry to keep for later: the app and its settings, or nothing when it isn't listed.
    func original(of app: String) -> [Any] {
        index(of: app).map { [entries[$0].app, entries[$0].settings] } ?? []
    }

    /// Puts back what `original(of:)` gave, in the same place, or takes the app off the list if it wasn't there.
    mutating func putBack(_ original: [Any], for app: String) {
        let index = index(of: app)
        if original.count == 2 {
            if let index { entries[index].settings = original[1] } else { entries.append((original[0], original[1])) }
        } else if let index {
            entries.remove(at: index)
        }
    }

    /// Saved through macOS's preferences service, which tells the menu bar right away. Writing the file directly
    /// goes unnoticed until the menu bar restarts, so `defaults` is only the fallback.
    func save() throws {
        let flat = entries.flatMap { [$0.app, $0.settings] }
        guard let data = try? PropertyListSerialization.data(fromPropertyList: flat, format: .binary, options: 0)
        else { throw Problem("Couldn’t change the icon. Try again") }
        CFPreferencesSetValue(
            Self.key as CFString, data as CFData, domain as CFString, kCFPreferencesCurrentUser,
            kCFPreferencesAnyHost)
        if CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) { return }
        Log.settings.notice("icon: preferences service refused the write; using defaults")
        let hex = data.map { String(format: "%02x", $0) }.joined()
        guard Defaults.run(["write", domain, Self.key, "-data", hex]) != nil else {
            throw Problem("macOS blocked it. Allow settings access again")
        }
    }
}
