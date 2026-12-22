import ConsoleKit
import Foundation

/// Runs `/usr/bin/defaults`. A separate process asks cfprefsd for what is really saved, and writes with the access
/// the user gave Console, where an in-process CFPreferences write to another app's domain can be refused.
enum Defaults {
    @discardableResult
    static func run(_ arguments: [String]) -> Data? {
        Command.run("/usr/bin/defaults", arguments)
    }

    /// A whole domain as saved on disk, or nil when it can't be read. `defaults` prints an empty dictionary for a
    /// domain it can't read, and every domain Console reads has keys, so empty counts as unreadable: writing back
    /// a list read as empty would wipe the user's.
    static func export(_ domain: String) -> [String: Any]? {
        guard let data = run(["export", domain, "-"]),
            let values = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any],
            !values.isEmpty
        else { return nil }
        return values
    }
}
