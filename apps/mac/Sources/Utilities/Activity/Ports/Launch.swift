import Darwin
import Foundation

/// What a process was started with: its arguments, and the few settings that say which agent started it. Nothing else
/// of its environment is kept, since it can hold passwords and keys.
struct Launch: Sendable {
    var arguments: [String] = []
    var agent: [String: String] = [:]
    private static let kept: Set<String> = ["CLAUDECODE", "CLAUDE_PID", "CODEX_THREAD_ID"]

    init(arguments: [String] = [], agent: [String: String] = [:]) {
        self.arguments = arguments
        self.agent = agent
    }

    /// Empty for other users' processes, which macOS doesn't show.
    init(_ pid: pid_t) {
        var name = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        var buffer: [UInt8] = []
        if sysctl(&name, 3, nil, &size, nil, 0) == 0, size > 0 {
            buffer = [UInt8](repeating: 0, count: size)
            if sysctl(&name, 3, &buffer, &size, nil, 0) != 0 { size = 0 }
        }
        self.init(buffer.prefix(size))
    }

    /// How macOS lays it out: the number of arguments, the executable, zeros, the arguments, then the environment.
    init(_ buffer: ArraySlice<UInt8>) {
        let width = MemoryLayout<Int32>.size
        guard buffer.count > width else { return }
        let count = max(Int(Array(buffer.prefix(width)).withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }), 0)
        let rest = buffer.dropFirst(width).drop { $0 != 0 }.drop { $0 == 0 }
        let texts = rest.split(separator: 0, omittingEmptySubsequences: false)
        arguments = texts.prefix(count).map { String(decoding: $0, as: UTF8.self) }
        for text in texts.dropFirst(count) {
            guard let equals = text.firstIndex(of: UInt8(ascii: "=")) else { continue }
            let name = String(decoding: text[..<equals], as: UTF8.self)
            if Self.kept.contains(name) {
                agent[name] = String(decoding: text[text.index(after: equals)...], as: UTF8.self)
            }
        }
    }

    /// The script a runtime such as Node or Python was given, without its folder and ending: "chroma-mcp".
    var script: String? {
        guard let path = arguments.dropFirst().first(where: { !$0.hasPrefix("-") }), !path.contains(" ") else {
            return nil
        }
        let name = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        return name.isEmpty ? nil : name
    }
}
