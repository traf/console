import AppKit
import ConsoleKit

/// Frees an app's memory the way the user would: apps are asked to quit, so they can save or ask about unsaved
/// work, and booted simulators are shut down through `simctl`. Nothing is force quit.
enum Quit {
    static func app(_ usage: AppMemory.Usage) {
        guard canQuit(usage) else { return }
        if usage.path == AppMemory.simulators {
            Task.detached(priority: .userInitiated) { shutDownSimulators() }
            return
        }
        let running = NSWorkspace.shared.runningApplications.filter { $0.bundleURL?.path == usage.path }
        if running.isEmpty {
            // Not a regular app (a command-line tool shipped in a bundle): ask its own processes to end. Only those
            // still running from inside it: the reading is seconds old, a number may belong to something else by
            // now, and what it started (git, a shell, a macOS helper) isn't its to end.
            for pid in usage.pids where Processes.executable(of: pid)?.hasPrefix(usage.path + "/") == true {
                kill(pid, SIGTERM)
            }
        } else {
            running.forEach { $0.terminate() }
        }
    }

    /// Whether this row can be quit from Console: not Console itself, and not a part of macOS.
    static func canQuit(_ usage: AppMemory.Usage, inDock: Set<String> = appsInDock) -> Bool {
        usage.path != Bundle.main.bundlePath && !isPartOfMacOS(usage.path, inDock: inDock)
    }

    /// Paths of running apps that show in the Dock.
    static var appsInDock: Set<String> {
        Set(
            NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
                .compactMap { $0.bundleURL?.path })
    }

    /// Notification Center, the Dock, the login window: macOS reopens them at once, or logs the user out. Apple's
    /// apps the user opens, such as Mail or Safari, live in an Applications folder and show in the Dock.
    static func isPartOfMacOS(_ path: String, inDock: Set<String>) -> Bool {
        guard path.hasPrefix("/System/") || path.hasPrefix("/Library/Apple/") else { return false }
        return !path.contains("/System/Applications/") || !inDock.contains(path)
    }

    private static func shutDownSimulators() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        process.arguments = ["simctl", "shutdown", "all"]
        try? process.run()
        process.waitUntilExit()
    }
}
