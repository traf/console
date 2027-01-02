import ConsoleKit
import IOKit.pwr_mgt

/// The Mac's lid. macOS only decides whether to sleep as it closes, so once Stim+ ends under a closed one, nothing else
/// would put the Mac to sleep.
enum Lid {
    /// Closed, with macOS's own say on whether that means sleep. It doesn't with an external display in use.
    static func wantsSleep() -> Bool {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return false }
        defer { IOObjectRelease(root) }
        return [kAppleClamshellStateKey, kAppleClamshellCausesSleepKey].allSatisfy { key in
            IORegistryEntryCreateCFProperty(root, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Bool
                == true
        }
    }

    /// What Sleep in the Apple menu does. Stim's own hold only stops the Mac from dozing off when idle.
    static func sleep() {
        let port = IOPMFindPowerManagement(mach_port_t(MACH_PORT_NULL))
        defer { IOServiceClose(port) }
        let result = IOPMSleepSystem(port)
        if result != kIOReturnSuccess { Log.stim.error("sleep with the lid closed: \(result)") }
    }
}
