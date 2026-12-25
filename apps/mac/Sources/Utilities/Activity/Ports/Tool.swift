import Darwin
import Foundation

/// What a process is, by the name its user knows: "next" or "vite" rather than the node that runs them.
enum Tool {
    /// Programs that run someone else's code, so their own name says little.
    private static let runners = ["node", "bun", "deno", "python", "ruby", "php"]
    /// Options followed by a file that isn't the one being run.
    private static let loads: Set<String> = ["-r", "--require", "--import", "--loader", "--experimental-loader"]

    static func isRunner(_ path: String) -> Bool {
        let name = URL(fileURLWithPath: path).lastPathComponent.lowercased()
        return runners.contains { name.hasPrefix($0) }
    }

    /// The tool in what a runner was started with, if it says. `arguments` leaves out the program itself.
    static func name(in arguments: [String]) -> String? {
        var rest = arguments[...]
        while let argument = rest.popFirst() {
            if argument == "-m" { return rest.first }
            if loads.contains(argument) {
                rest = rest.dropFirst()
            } else if !argument.hasPrefix("-"), argument.contains("/") || argument.contains(".") {
                return name(ofScript: argument)
            }
        }
        return nil
    }

    /// A package's name for a script inside one, such as "wrangler" for its `cli.js`; any other goes by its own.
    private static func name(ofScript path: String) -> String {
        let parts = path.split(separator: "/").map(String.init)
        guard let modules = parts.lastIndex(of: "node_modules"), parts.count > modules + 1 else {
            return parts.last ?? path
        }
        let package = parts[modules + 1]
        guard package == ".bin" || package.hasPrefix("@"), parts.count > modules + 2 else { return package }
        return package == ".bin" ? parts[modules + 2] : "\(package)/\(parts[modules + 2])"
    }

    /// What a process was started with, without the program itself. Never kept or shown: it can hold secrets.
    static func arguments(of pid: pid_t) -> [String] {
        var request = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&request, 3, nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return [] }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctl(&request, 3, &bytes, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return [] }
        // A count, the program's path, padding, then that many arguments. The environment comes after.
        let count = bytes.withUnsafeBytes { Int($0.loadUnaligned(as: Int32.self)) }
        let texts = bytes[MemoryLayout<Int32>.size..<size].drop { $0 != 0 }.drop { $0 == 0 }
        return texts.split(separator: 0, maxSplits: max(count, 0), omittingEmptySubsequences: false)
            .prefix(max(count, 0)).dropFirst().map { String(decoding: $0, as: UTF8.self) }
    }
}
