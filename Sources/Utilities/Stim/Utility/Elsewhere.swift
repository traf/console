import AppKit
import IOKit.pwr_mgt

/// What other apps are doing to keep this Mac awake, so Stim's cards show the Mac's real state rather than only
/// Console's own session. Read from the same power management records `pmset -g assertions` lists.
struct Elsewhere: Equatable, Sendable {
    /// Another process keeping the display awake, such as `caffeinate -d`, a video call or a playing video.
    var display: Holder?
    /// Sleep turned off system-wide (`pmset disablesleep 1`) by something other than Stim+, so the Mac stays
    /// awake with the lid closed.
    var sleepDisabled = false

    struct Holder: Equatable, Sendable {
        let pid: pid_t
        let name: String
        /// `caffeinate` exists only to keep the Mac awake, so stopping it is what turning Stim off means.
        var isCaffeinate: Bool { name == "caffeinate" }
    }

    static func read() -> Elsewhere {
        Elsewhere(display: displayHolder(), sleepDisabled: isSleepDisabled())
    }

    private static let displayTypes: Set<String> = [
        kIOPMAssertionTypePreventUserIdleDisplaySleep, kIOPMAssertionTypeNoDisplaySleep,
    ]

    private static func displayHolder() -> Holder? {
        var raw: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&raw) == kIOReturnSuccess,
            let byProcess = raw?.takeRetainedValue() as? [NSNumber: [[String: Any]]]
        else { return nil }
        let own = ProcessInfo.processInfo.processIdentifier
        // Only holds that are on (one can stay listed after timing out), and the same app each time when several do.
        let pid = byProcess.filter { pid, assertions in
            pid.int32Value != own
                && assertions.contains {
                    displayTypes.contains($0[kIOPMAssertionTypeKey] as? String ?? "")
                        && ($0[kIOPMAssertionLevelKey] as? Int).map { $0 == kIOPMAssertionLevelOn } ?? true
                }
        }.keys.map(\.int32Value).min()
        return pid.map { Holder(pid: $0, name: name(of: $0)) }
    }

    /// The power manager's own flag, the one `pmset -g` prints as SleepDisabled.
    static func isSleepDisabled() -> Bool {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return false }
        defer { IOObjectRelease(root) }
        let value = IORegistryEntryCreateCFProperty(root, "SleepDisabled" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue()
        return (value as? Bool) ?? false
    }

    private static func name(of pid: pid_t) -> String {
        if let app = NSRunningApplication(processIdentifier: pid)?.localizedName { return app }
        var buffer = [CChar](repeating: 0, count: 256)
        proc_name(pid, &buffer, UInt32(buffer.count))
        let name = String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        return name.isEmpty ? "Another app" : name
    }
}
