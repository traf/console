import Foundation

/// Short sizes in the units macOS shows them in: memory in binary units, disks in decimal ones. One decimal
/// below 10 ("2.5 GB"), whole numbers above ("646 MB"), so values stay short and steady.
public enum Bytes {
    public enum Unit: Sendable {
        case memory, file
        var base: Double { self == .memory ? 1024 : 1000 }
    }

    public static func text(_ bytes: UInt64, unit: Unit) -> String {
        let (number, symbol) = parts(bytes, unit: unit)
        return "\(number) \(symbol)"
    }

    /// "28 of 64 GB": the used amount in the total's unit, so the pair reads as one.
    public static func fraction(_ used: UInt64, of total: UInt64, unit: Unit) -> String {
        let (number, symbol) = parts(total, unit: unit)
        let scale = pow(unit.base, Double(symbols.firstIndex(of: symbol) ?? 0))
        return "\(format(Double(used) / scale)) of \(number) \(symbol)"
    }

    private static let symbols = ["B", "KB", "MB", "GB", "TB", "PB"]

    private static func parts(_ bytes: UInt64, unit: Unit) -> (String, String) {
        var value = Double(bytes)
        var index = 0
        // Moves up a unit once the shown number would reach the next one: 9.96 GB reads "10 GB", 999.7 MB "1.0 GB".
        while rounded(value) >= unit.base, index < symbols.count - 1 {
            value /= unit.base
            index += 1
        }
        return (format(value), symbols[index])
    }

    /// The number as shown: one decimal below 10, whole above.
    private static func rounded(_ value: Double) -> Double {
        value < 9.95 ? (value * 10).rounded() / 10 : value.rounded()
    }

    private static func format(_ value: Double) -> String {
        rounded(value) < 10
            ? value.formatted(.number.precision(.fractionLength(1)))
            : value.formatted(.number.precision(.fractionLength(0)))
    }
}
