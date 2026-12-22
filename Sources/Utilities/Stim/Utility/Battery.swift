import Foundation
import IOKit.ps

/// Watches the power source so Stim+ can end before a closed Mac runs out of charge.
@MainActor
final class Battery {
    static let floor = 10
    var onChange: (() -> Void)?

    init() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        let source = IOPSNotificationCreateRunLoopSource(
            { context in
                guard let context else { return }
                MainActor.assumeIsolated { Unmanaged<Battery>.fromOpaque(context).takeUnretainedValue().onChange?() }
            }, context)?.takeRetainedValue()
        // Common modes keep notifications coming while the menu is open. Battery lives as long as the app.
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
    }

    /// Percent charge while running on battery; nil on the power adapter or a Mac without a battery.
    var dischargingLevel: Int? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
            (IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String?) == kIOPMBatteryPowerKey,
            let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        for source in sources {
            // The Mac's own battery, not a UPS or other power source that reports a charge.
            guard
                let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                let current = description[kIOPSCurrentCapacityKey] as? Int,
                let maximum = description[kIOPSMaxCapacityKey] as? Int, maximum > 0
            else { continue }
            return current * 100 / maximum
        }
        return nil
    }
}
