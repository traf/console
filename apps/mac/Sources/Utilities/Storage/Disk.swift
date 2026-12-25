import Foundation

/// The startup disk.
struct Disk: Sendable {
    /// Free space, counting what macOS can free on demand (caches, purgeable files), like Finder and System
    /// Settings do.
    let free: UInt64
    private let total: UInt64

    /// How full it is. Nil when macOS doesn't say how big it is.
    var usedShare: Double? { total > 0 ? 1 - Double(free) / Double(total) : nil }

    init() {
        let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey,
        ])
        free = UInt64(max(values?.volumeAvailableCapacityForImportantUsage ?? 0, 0))
        total = UInt64(max(values?.volumeTotalCapacity ?? 0, 0))
    }
}
