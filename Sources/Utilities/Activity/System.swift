import Darwin
import Foundation

/// Whole-Mac readings from public kernel and file system APIs. Each call is cheap and safe off the main thread.
enum System {
    private static let host = mach_host_self()
    static let memoryTotal = ProcessInfo.processInfo.physicalMemory
    static let cores = ProcessInfo.processInfo.activeProcessorCount

    /// Memory in use the way Activity Monitor counts it: app memory, wired and compressed.
    static func memoryUsed() -> UInt64 {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        let app =
            UInt64(stats.internal_page_count) - min(UInt64(stats.purgeable_count), UInt64(stats.internal_page_count))
        let pages = app + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
        return pages * UInt64(getpagesize())
    }

    /// Processor time since boot, across all cores. CPU load is the busy share of the change between two reads.
    struct Ticks: Sendable {
        /// User, system, idle and nice. macOS keeps them as 32-bit counters that wrap after months of uptime, so
        /// changes are taken in 32 bits, where a wrap still subtracts right.
        var counts: [UInt32] = [0, 0, 0, 0]

        static func now() -> Ticks {
            var info = host_cpu_load_info()
            var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
            let result = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                    host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
                }
            }
            guard result == KERN_SUCCESS else { return Ticks() }
            return Ticks(counts: [info.cpu_ticks.0, info.cpu_ticks.1, info.cpu_ticks.2, info.cpu_ticks.3])
        }

        func load(since earlier: Ticks) -> Double {
            let change = zip(counts, earlier.counts).map { Double($0 &- $1) }
            let total = change.reduce(0, +)
            return total == 0 ? 0 : (change[0] + change[1] + change[3]) / total
        }
    }
}
