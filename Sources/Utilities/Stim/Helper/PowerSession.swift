import Foundation
import IOKit
import StimSupport

/// All power changes and recovery run on this one queue. No client supplies a command or path.
final class PowerSession: @unchecked Sendable {
    private let queue = DispatchQueue(label: "systems.visual.console.stim.power")
    private let marker: URL
    private let command: @Sendable ([String]) throws -> String
    private var owner: UUID?
    private var recovery: DispatchSourceTimer?
    private var watchdog: DispatchSourceTimer?
    private var expires: TimeInterval = 0
    private let clock: @Sendable () -> TimeInterval

    init(
        marker: URL = URL(fileURLWithPath: "/var/db/systems.visual.console.stim/active"),
        command: @escaping @Sendable ([String]) throws -> String = PowerSession.pmset,
        clock: @escaping @Sendable () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.marker = marker
        self.command = command
        self.clock = clock
        queue.async { self.restoreIfNeeded() }
    }

    func change(_ enabled: Bool, owner: UUID, reply: @escaping @Sendable (String?) -> Void) {
        queue.async {
            do {
                if enabled {
                    guard self.owner == nil || self.owner == owner else {
                        throw Self.failure("Stim+ is already on in another copy of Console")
                    }
                    if self.owner == owner { reply(nil); return }
                    self.restoreIfNeeded()
                    guard !FileManager.default.fileExists(atPath: self.marker.path) else {
                        throw Self.failure("Still turning sleep back on. Try again in a sec")
                    }
                    let settings = try self.command(["-g"])
                    let disabled = settings.split(separator: "\n").compactMap { line -> String? in
                        let parts = line.split(whereSeparator: { $0.isWhitespace })
                        return parts.first == "SleepDisabled" ? parts.last.map(String.init) : nil
                    }.first
                    // Newer macOS leaves SleepDisabled out of `pmset -g` while it's off, so a missing line means sleep is on.
                    guard settings.contains("Currently in use"), (disabled ?? "0") == "0" else {
                        throw Self.failure(
                            "Sleep is already disabled or its state could not be read. Restore it before enabling Stim+."
                        )
                    }
                    try FileManager.default.createDirectory(
                        at: self.marker.deletingLastPathComponent(), withIntermediateDirectories: true,
                        attributes: [.posixPermissions: 0o700])
                    // Journal before changing the persistent setting; launchd restarts recover after a crash or reboot.
                    try Data("owned\n".utf8).write(to: self.marker, options: .atomic)
                    let journal = try FileHandle(forWritingTo: self.marker)
                    defer { try? journal.close() }
                    try journal.synchronize()
                    do { _ = try self.command(["disablesleep", "1"]) } catch { self.restoreIfNeeded(); throw error }
                    self.owner = owner
                    self.expires = self.clock() + StimService.leaseDuration
                    self.startWatchdog()
                } else if self.owner == owner || self.owner == nil {
                    self.owner = nil
                    self.watchdog?.cancel(); self.watchdog = nil
                    self.restoreIfNeeded()
                    if FileManager.default.fileExists(atPath: self.marker.path) {
                        throw Self.failure("Still turning sleep back on. Hang on")
                    }
                } else {
                    throw Self.failure(
                        "Another Stim+ session is still active. Wait for its lease to expire, then retry.")
                }
                reply(nil)
            } catch {
                // Only its own words go back to the panel; macOS's read like "The operation couldn't be completed".
                let own = (error as NSError).domain == StimService.name
                reply(own ? error.localizedDescription : "Couldn’t change sleep settings")
            }
        }
    }

    func renew(_ owner: UUID, reply: @escaping @Sendable (String?) -> Void) {
        queue.async {
            self.expireIfNeeded()
            guard self.owner == owner else {
                reply("The Stim+ session expired. Enable it again to start a new session."); return
            }
            self.expires = self.clock() + StimService.leaseDuration
            reply(nil)
        }
    }

    private func startWatchdog() {
        watchdog?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler { [weak self] in self?.expireIfNeeded() }
        watchdog = timer
        timer.resume()
    }

    private func expireIfNeeded() {
        guard owner != nil, clock() >= expires else { return }
        owner = nil
        watchdog?.cancel(); watchdog = nil
        restoreIfNeeded()
    }

    func shutdown(_ completion: @escaping @Sendable () -> Void) {
        queue.async {
            self.owner = nil
            self.watchdog?.cancel(); self.watchdog = nil
            self.restoreIfNeeded()
            completion()
        }
    }

    func disconnect(_ owner: UUID) { change(false, owner: owner) { _ in } }

    private func restoreIfNeeded() {
        guard owner == nil, FileManager.default.fileExists(atPath: marker.path) else { return }
        do {
            _ = try command(["disablesleep", "0"])
            try FileManager.default.removeItem(at: marker)
            recovery?.cancel(); recovery = nil
        } catch {
            guard recovery == nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now() + 1, repeating: 1)
            timer.setEventHandler { [weak self] in self?.restoreIfNeeded() }
            recovery = timer
            timer.resume()
        }
    }

    private static func failure(_ text: String) -> NSError {
        NSError(domain: StimService.name, code: 1, userInfo: [NSLocalizedDescriptionKey: text])
    }

    private static func pmset(_ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = arguments
        process.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LANG": "C"]
        let pipe = Pipe()
        process.standardOutput = pipe; process.standardError = pipe
        try process.run()
        // A wedged command must not block lease expiry or restoration forever.
        let timeout = DispatchWorkItem {
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 3, execute: timeout)
        defer { timeout.cancel() }
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw Self.failure("Couldn’t change sleep settings")
        }
        if arguments.first == "disablesleep" {
            let expected = arguments.last == "1"
            let deadline = Date().addingTimeInterval(2)
            // No key at all means sleep was never turned off.
            while (sleepDisabled() ?? false) != expected {
                guard Date() < deadline else { throw Self.failure("Sleep settings didn’t change. Try again") }
                Thread.sleep(forTimeInterval: 0.1)
            }
        }
        return output
    }

    private static func sleepDisabled() -> Bool? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        return
            (IORegistryEntryCreateCFProperty(service, "SleepDisabled" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? NSNumber)?.boolValue
    }
}
