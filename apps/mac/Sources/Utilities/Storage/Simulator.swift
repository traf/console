import ConsoleKit
import Foundation

/// An iOS simulator and the space it takes. Unlike everything else here, what's inside doesn't come back: apps,
/// photos and settings are gone once it's erased, so each one is erased on its own, after a second click.
struct Simulator: Identifiable, Sendable {
    let id: String
    let name: String
    /// What it runs, such as "iOS 27.2".
    let system: String
    let bytes: UInt64
    let isRunning: Bool

    /// A fresh one takes a few megabytes; below this there's nothing to gain.
    private static let least: UInt64 = 100_000_000

    /// Simulators worth erasing, largest first.
    static func all(in home: URL) -> [Simulator] {
        // Without a simulator there's no Xcode to ask, and asking would offer to install it.
        let devices = home.appending(path: "Library/Developer/CoreSimulator/Devices").path
        guard FileManager.default.fileExists(atPath: devices),
            let output = Command.run("/usr/bin/xcrun", ["simctl", "list", "devices", "-j"])
        else { return [] }
        return parse(output)
    }

    static func parse(_ output: Data) -> [Simulator] {
        struct List: Decodable {
            struct Device: Decodable {
                let udid: String
                let name: String
                let state: String
                let isAvailable: Bool?
                let dataPathSize: UInt64?
            }
            let devices: [String: [Device]]
        }
        guard let list = try? JSONDecoder().decode(List.self, from: output) else { return [] }
        return list.devices.flatMap { runtime, devices in
            devices.filter { $0.isAvailable != false && $0.dataPathSize ?? 0 >= least }.map {
                Simulator(
                    id: $0.udid, name: $0.name, system: system(runtime), bytes: $0.dataPathSize ?? 0,
                    isRunning: $0.state != "Shutdown")
            }
        }.sorted { ($0.bytes, $1.id) > ($1.bytes, $0.id) }
    }

    /// "com.apple.CoreSimulator.SimRuntime.iOS-27-2" as "iOS 27.2".
    private static func system(_ runtime: String) -> String {
        let parts = (runtime.components(separatedBy: ".").last ?? runtime).components(separatedBy: "-")
        return parts[0] + " " + parts.dropFirst().prefix { Int($0) != nil }.joined(separator: ".")
    }

    /// Back to how it was when new. Xcode refuses while it's running.
    func erase() -> Bool { Command.run("/usr/bin/xcrun", ["simctl", "erase", id]) != nil }
}
