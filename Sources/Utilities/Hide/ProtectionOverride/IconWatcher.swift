import AppKit
import ConsoleKit
import Foundation

/// Says when macOS puts the Protection Override icon in the menu bar. macOS drops the icon while no app uses the
/// permission and makes a new one the next time an app does, which shows whatever the settings say. No API or
/// window tells Console, but AXVisualSupportAgent logs it, so this follows that one line.
@MainActor
final class IconWatcher {
    nonisolated private static let agent = "AXVisualSupportAgent"
    nonisolated private static let message = "Showing the menu extra"
    private let onShown: @MainActor () -> Void
    private var process: Process?

    init(onShown: @escaping @MainActor () -> Void) {
        self.onShown = onShown
        // Left alone, `log` would outlive Console until its next line.
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.stop() } }
    }

    /// Starts following the log. Does nothing while it's already running, so it's safe to call on every check.
    func start() {
        guard process?.isRunning != true else { return }
        stop()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        process.arguments = [
            "stream", "--style", "compact", "--predicate",
            "process == \"\(Self.agent)\" AND eventMessage CONTAINS \"\(Self.message)\"",
        ]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            guard Self.isShown(in: String(decoding: data, as: UTF8.self)) else { return }
            Task { @MainActor in self?.onShown() }
        }
        do {
            try process.run()
            self.process = process
        } catch {
            output.fileHandleForReading.readabilityHandler = nil
            Log.settings.error("icon: can't follow the log: \(error.localizedDescription, privacy: .public)")
        }
    }

    func stop() {
        guard let process else { return }
        (process.standardOutput as? Pipe)?.fileHandleForReading.readabilityHandler = nil
        if process.isRunning { process.terminate() }
        self.process = nil
    }

    /// Only a line from the agent counts: `log` first prints the filter itself, which has the same words in it.
    nonisolated static func isShown(in output: String) -> Bool {
        output.split(separator: "\n").contains { $0.contains(" \(agent)[") && $0.contains(message) }
    }
}
