import ConsoleKit
import Foundation
import Observation

/// How much of each AI plan is used. Asking starts that service's own tool, which for Claude keeps a core busy for
/// seconds, so it only asks as the panel opens, and not again soon after an answer.
@MainActor
@Observable
public final class Usage: Utility {
    public let name = "AI usage"
    public let icon = Icon.gauge
    /// The last answer from each, kept for next time, so opening the panel shows it right away.
    private var plans: [Service: Plan] = [:]
    private var failed: Set<Service> = []
    /// When these were last looked at, since a limit can start over between answers.
    private var now = Date.now
    @ObservationIgnored private var answered: [Service: Date] = [:]
    @ObservationIgnored private var asking: Task<Void, Never>?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let ask: @Sendable (Service) -> Service.Answer
    private static let shelfLife: TimeInterval = 5 * 60

    public convenience init() { self.init(defaults: .standard) { $0.ask() } }

    init(defaults: UserDefaults, ask: @escaping @Sendable (Service) -> Service.Answer) {
        self.defaults = defaults
        self.ask = ask
        for service in Service.allCases {
            plans[service] = defaults.data(forKey: Self.key(service)).flatMap {
                try? JSONDecoder().decode(Plan.self, from: $0)
            }
        }
    }

    public var isEmpty: Bool { plans.isEmpty }

    public var meters: [Meter] {
        [
            plans[.claude].map {
                Meter(
                    icon: .claude, title: "Claude", value: $0.text(at: now), short: $0.short(at: now),
                    share: $0.share(at: now))
            },
            plans[.codex].map {
                Meter(
                    icon: .openai, title: "Codex", value: $0.text(at: now), short: $0.short(at: now),
                    share: $0.share(at: now))
            },
        ].compactMap(\.self)
    }

    public var notices: [Notice] {
        Service.allCases.filter { failed.contains($0) && plans[$0] != nil }.map {
            Notice("\($0.rawValue) usage didn’t update. Check your connection")
        }
    }

    public func panelDidOpen() {
        now = .now
        Task { await refresh() }
    }

    /// An answer on its way when the panel closes is still taken, so it's there the next time.
    public func refresh() async {
        if let asking { return await asking.value }
        let due = Service.allCases.filter { answered[$0].map { -$0.timeIntervalSinceNow >= Self.shelfLife } ?? true }
        guard !due.isEmpty else { return }
        let task = Task {
            await withTaskGroup { group in
                for service in due {
                    group.addTask(priority: .utility) { [ask] in (service, ask(service)) }
                }
                for await (service, answer) in group { take(answer, from: service) }
            }
        }
        asking = task
        await task.value
        asking = nil
    }

    private func take(_ answer: Service.Answer, from service: Service) {
        now = .now
        if answer == .failed {
            failed.insert(service)
            return
        }
        failed.remove(service)
        answered[service] = now
        if case .plan(let found) = answer {
            plans[service] = found
            defaults.set(try? JSONEncoder().encode(found), forKey: Self.key(service))
        } else {
            plans[service] = nil
            defaults.removeObject(forKey: Self.key(service))
        }
    }

    private static func key(_ service: Service) -> String { "usage.\(service.rawValue)" }
}
