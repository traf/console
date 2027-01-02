import Foundation

/// How much of a plan is used, by each of its limits, shortest first.
struct Plan: Codable, Equatable, Sendable {
    let limits: [Limit]

    /// Nil without any, as for an account that pays by use.
    init?(_ limits: [Limit]) {
        guard !limits.isEmpty else { return nil }
        self.limits = limits.sorted { $0.minutes < $1.minutes }
    }

    struct Limit: Codable, Equatable, Sendable {
        /// From 0 to 1.
        let used: Double
        /// How long it lasts before starting over.
        let minutes: Int
        /// Nil while nothing has been used, so its time hasn't started.
        let resets: Date?

        /// What was used is only true until it starts over.
        func share(at now: Date) -> Double {
            if let resets, resets <= now { return 0 }
            return min(max(used, 0), 1)
        }

        func percent(at now: Date) -> String { "\(Int((share(at: now) * 100).rounded()))%" }

        /// A few hours are the session going on now.
        var period: String {
            switch minutes {
            case ...(24 * 60): "now"
            case ...(7 * 24 * 60): "week"
            default: "month"
            }
        }

        func short(at now: Date) -> String { "\(percent(at: now)) \(period)" }
    }

    /// "38% now, 71% week", or "71% used this week" with only one.
    func text(at now: Date) -> String {
        if limits.count == 1, let only = limits.first {
            return "\(only.percent(at: now)) used \(only.period == "now" ? "now" : "this \(only.period)")"
        }
        return limits.map { $0.short(at: now) }.joined(separator: ", ")
    }

    /// The limit closest to running out, for where only one fits.
    func short(at now: Date) -> String { closest(at: now)?.short(at: now) ?? "" }
    func share(at now: Date) -> Double { closest(at: now)?.share(at: now) ?? 0 }

    private func closest(at now: Date) -> Limit? { limits.max { $0.share(at: now) < $1.share(at: now) } }
}
