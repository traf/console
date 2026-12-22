import ConsoleKit
import Testing

@testable import Activity

/// Numbers as the panel shows them.
struct ReadingTests {
    @Test(arguments: [
        (UInt64(999_700_000), "1.0 GB"), (9_960_000_000, "10 GB"), (950_000, "950 KB"), (9_940_000, "9.9 MB"),
        (2_500_000_000, "2.5 GB"), (646_000_000, "646 MB"), (0, "0.0 B"),
    ])
    func diskSizes(bytes: UInt64, text: String) {
        #expect(Bytes.text(bytes, unit: .file) == text)
    }

    @Test func memorySizesUseBinaryUnits() {
        #expect(Bytes.text(1_073_741_824 * 1023 / 1024 + 1_000_000, unit: .memory) == "1.0 GB")
        #expect(Bytes.fraction(27 * 1_073_741_824, of: 64 * 1_073_741_824, unit: .memory) == "27/64 GB")
    }

    @Test func copiesOfAnAppShareARow() {
        let apps = [("/a/Other.app", 25), ("/a/Tool.app", 10), ("/b/Tool.app", 20)].map {
            AppMemory.Usage(path: $0.0, bytes: $0.1, pids: [])
        }
        let groups = AppMemory.grouped(apps) { $0.hasSuffix("/Tool.app") ? "tool" : $0 }
        #expect(groups.map(\.id) == ["tool", "/a/Other.app"])
        #expect(groups.map(\.bytes) == [30, 25])
        #expect(groups[0].path == "/b/Tool.app")
    }

    /// The counters are 32-bit and wrap after months of uptime; the load across a wrap is still right.
    @Test func cpuLoadSurvivesACounterWrapping() {
        let before = System.Ticks(counts: [UInt32.max - 10, 100, UInt32.max - 30, 0])
        let after = System.Ticks(counts: [20, 110, 30, 0])
        // Busy: 31 + 10 + 0, idle: 61.
        #expect(abs(after.load(since: before) - 41.0 / 102.0) < 0.0001)
    }
}
