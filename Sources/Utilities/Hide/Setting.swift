import Foundation

/// One macOS preference a tweak changes: the value it sets, and how to save and restore what was there before.
/// This is the `defaults write` people run in Terminal, made reversible.
struct Setting: Sendable {
    enum Value: Sendable {
        case bool(Bool)

        var arguments: [String] {
            switch self {
            case .bool(let value): ["-bool", value ? "true" : "false"]
            }
        }

        /// The value `defaults read` prints for it.
        var printed: String {
            switch self {
            case .bool(let value): value ? "1" : "0"
            }
        }
    }

    let domain: String
    let key: String
    let value: Value
    var currentHost = false

    /// What's saved now as `defaults read` prints it, or nil when the key isn't set.
    func read() -> String? {
        Defaults.run(scope + ["read", domain, key]).map {
            String(decoding: $0, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    func apply() -> Bool {
        Defaults.run(scope + ["write", domain, key] + value.arguments) != nil
    }

    /// Puts back what `read()` returned before the change: the same value, or no key at all.
    func restore(_ original: String?) -> Bool {
        guard let original else {
            Defaults.run(scope + ["delete", domain, key])
            return read() == nil
        }
        let arguments: [String] =
            switch value {
            case .bool: ["-bool", original == "1" ? "true" : "false"]
            }
        return Defaults.run(scope + ["write", domain, key] + arguments) != nil
    }

    private var scope: [String] { currentHost ? ["-currentHost"] : [] }
}
