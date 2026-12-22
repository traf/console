import Foundation

/// The startup disk.
enum Disk {
    /// Free space, counting what macOS can free on demand (caches, purgeable files), like Finder and System
    /// Settings do.
    static func free() -> UInt64 {
        let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey
        ])
        return UInt64(max(values?.volumeAvailableCapacityForImportantUsage ?? 0, 0))
    }
}
