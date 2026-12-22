import Foundation
import notify

/// The Live Activity macOS shows for each app holding System & App Protection Override.
/// Hidden apps are listed in `com.apple.universalaccess`; AXVisualSupportAgent re-reads the list when notified.
enum LiveActivities {
    static let domain = "com.apple.universalaccess"
    private static let hiddenKey = "APIUsageLiveActivityHiddenClients"
    private static let changed = "com.apple.accessibility.api-usage.live-activity-hidden-clients.changed"

    private typealias Setter = @convention(c) (CFString, Bool) -> Bool
    /// macOS's own setter, private to libAccessibility. Its write can be silently refused, so every change is
    /// read back and finished with `defaults` when needed.
    private static let setter: Setter? = {
        guard let library = dlopen("/usr/lib/libAccessibility.dylib", RTLD_LAZY),
            let symbol = dlsym(library, "_AXAPIUsageSetLiveActivityHiddenForClient")
        else { return nil }
        return unsafeBitCast(symbol, to: Setter.self)
    }()

    /// Hides every app's Live Activity and returns the apps this call hid, so turning off shows only those.
    static func hideAll() -> [String] {
        guard let saved = Defaults.export(domain), let before = hidden(in: saved) else { return [] }
        let apps = clients(in: saved) + [Bundle.main.bundleIdentifier].compactMap { $0 }
        let pending = apps.filter { !before.contains($0) }
        set(pending, hidden: true)
        let after = hidden() ?? []
        return pending.filter { after.contains($0) }
    }

    /// Shows them again. Returns whether macOS saved it, so the list isn't forgotten while they're still hidden.
    static func show(_ apps: [String]) -> Bool {
        set(apps, hidden: false)
        guard let after = hidden() else { return apps.isEmpty }
        return !apps.contains { after.contains($0) }
    }

    private static func set(_ apps: [String], hidden isHidden: Bool) {
        guard !apps.isEmpty else { return }
        if let setter { for app in apps { _ = setter(app as CFString, isHidden) } }
        guard let saved = hidden() else { return }
        let unsaved = apps.filter { saved.contains($0) != isHidden }
        guard !unsaved.isEmpty else { return }
        let list = isHidden ? saved + unsaved : saved.filter { !unsaved.contains($0) }
        if Defaults.run(["write", domain, hiddenKey, "-array"] + list) != nil { notify_post(changed) }
    }

    /// The saved hidden list; nil when unreadable, so a failed read never overwrites other apps' choices.
    private static func hidden(in saved: [String: Any]? = Defaults.export(domain)) -> [String]? {
        guard let saved else { return nil }
        guard let value = saved[hiddenKey] else { return [] }
        return value as? [String]
    }

    /// Apps macOS has shown a Protection Override Live Activity for, by bundle ID or executable path.
    private static func clients(in saved: [String: Any]) -> [String] {
        guard let data = saved["DisplayInUseState"] as? Data,
            let state = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any],
            let entries = state["clients"] as? [[String: Any]]
        else { return [] }
        return entries.compactMap { entry in
            guard let key = (entry["client"] as? [String: Any])?["identityKey"] as? String else { return nil }
            for prefix in ["bundle:", "path:"] where key.hasPrefix(prefix) {
                return String(key.dropFirst(prefix.count))
            }
            return key
        }
    }
}
