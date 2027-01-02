import ConsoleKit
import Foundation
import Testing

@testable import Usage

/// What the AI services answer, and what the panel makes of it. With made-up answers: none of these start a service.
@MainActor
final class UsageTests {
    private let id = "UsageTests.\(UUID().uuidString)"
    private var defaults: UserDefaults { UserDefaults(suiteName: id)! }
    deinit { UserDefaults.standard.removePersistentDomain(forName: id) }

    private func usage(_ answer: @escaping @Sendable (Service) -> Service.Answer) -> Usage {
        Usage(defaults: defaults, ask: answer)
    }

    private nonisolated static func plan(session: Double? = nil, week: Double, resets: Date = .now + 3600) -> Plan {
        Plan(
            [
                .init(used: week, minutes: 10080, resets: resets),
                session.map { .init(used: $0, minutes: 300, resets: resets) },
            ].compactMap(\.self))!
    }

    private func read(_ service: Service, _ line: String) -> Service.Answer? { service.read(Data(line.utf8)) }

    // MARK: Reading answers

    @Test func readsClaude() {
        let answer = read(
            .claude,
            #"{"type":"control_response","response":{"subtype":"success","request_id":"limits","response":{"rate_limits_available":true,"rate_limits":{"five_hour":{"utilization":4,"resets_at":"2026-01-01T11:00:00+00:00"},"seven_day":{"utilization":10.8,"resets_at":"2026-01-03T03:00:00.250+00:00"},"seven_day_opus":null}}}}"#
        )
        guard case .plan(let found) = answer else { return #expect(Bool(false)) }
        #expect(found.limits.map(\.minutes) == [300, 10080])
        #expect(found.limits[0].resets == Date(timeIntervalSince1970: 1_767_265_200))
        #expect(found.limits[1].resets != nil)
        #expect(found.text(at: .distantPast) == "4% now, 11% week")
    }

    @Test func readsCodexByHowLongEachLimitLasts() {
        let week = read(
            .codex,
            #"{"id":2,"result":{"rateLimits":{"primary":{"usedPercent":12,"windowDurationMins":10080,"resetsAt":1767265200},"secondary":null}}}"#
        )
        guard case .plan(let found) = week else { return #expect(Bool(false)) }
        #expect(found.text(at: .distantPast) == "12% used this week")
        let both = read(
            .codex,
            #"{"id":2,"result":{"rateLimits":{"primary":{"usedPercent":30,"windowDurationMins":300,"resetsAt":null},"secondary":{"usedPercent":5,"windowDurationMins":10080,"resetsAt":null}}}}"#
        )
        guard case .plan(let found) = both else { return #expect(Bool(false)) }
        #expect(found.text(at: .now) == "30% now, 5% week")
    }

    @Test func tellsSignedOutFromOffline() {
        #expect(read(.codex, #"{"id":2,"error":{"code":-32600,"message":"Sign in"}}"#) == Service.Answer.none)
        #expect(read(.codex, #"{"id":2,"error":{"code":-32603,"message":"Offline"}}"#) == .failed)
        #expect(
            read(.claude, #"{"response":{"request_id":"limits","response":{"rate_limits_available":false}}}"#)
                == Service.Answer.none)
        #expect(read(.claude, #"{"response":{"request_id":"limits","error":"Unsupported"}}"#) == .failed)
    }

    @Test(arguments: Service.allCases)
    func skipsWhatElseTheySay(service: Service) {
        for line in ["not JSON", #"{"type":"system"}"#, #"{"id":1,"result":{}}"#, #"{"method":"note","params":{}}"#] {
            #expect(service.read(Data(line.utf8)) == nil)
        }
    }

    // MARK: What the panel shows

    @Test func showsTheLimitClosestToRunningOutWhereOneFits() {
        let plan = Self.plan(session: 0.38, week: 0.71)
        #expect(plan.text(at: .now) == "38% now, 71% week")
        #expect(plan.short(at: .now) == "71% week")
        #expect(plan.share(at: .now) == 0.71)
        #expect(Self.plan(session: 0.9, week: 0.71).short(at: .now) == "90% now")
    }

    @Test func aLimitThatStartedOverIsNotShownAsUsed() {
        #expect(Self.plan(week: 0.9, resets: .now - 60).text(at: .now) == "0% used this week")
    }

    @Test func isEmptyUntilAServiceHasLimits() async {
        let none = usage { _ in Service.Answer.none }
        await none.refresh()
        #expect(none.isEmpty && none.meters.isEmpty && none.notices.isEmpty)
        let claude = usage { $0 == .claude ? .plan(Self.plan(week: 0.2)) : .none }
        #expect(claude.isEmpty)
        await claude.refresh()
        #expect(!claude.isEmpty)
        #expect(claude.meters.map(\.title) == ["Claude"])
    }

    @Test func keepsTheLastAnswerWhenItCantUpdate() async {
        await usage { _ in .plan(Self.plan(week: 0.2)) }.refresh()
        let offline = usage { _ in .failed }
        #expect(offline.meters.count == 2 && offline.notices.isEmpty)
        await offline.refresh()
        #expect(offline.meters.map(\.short) == ["20% week", "20% week"])
        #expect(offline.notices.count == 2)
    }

    @Test func signingOutTakesItAway() async {
        await usage { _ in .plan(Self.plan(week: 0.2)) }.refresh()
        await usage { _ in Service.Answer.none }.refresh()
        #expect(usage { _ in .failed }.isEmpty)
    }

    @Test func asksAgainSoonOnlyAfterFailing() async {
        let asked = Asked()
        let section = usage {
            asked.add($0)
            return $0 == .claude ? .plan(Self.plan(week: 0.2)) : .failed
        }
        await section.refresh()
        await section.refresh()
        #expect(asked.count(.claude) == 1)
        #expect(asked.count(.codex) == 2)
    }

    // MARK: Asking a tool

    /// Off the main thread, which other tests time things on.
    private func ask(_ script: String, limit: Duration = .seconds(5)) async -> String? {
        await Task.detached {
            Command.ask("/bin/sh", ["-c", script], lines: ["one", "two"], folders: [], limit: limit) {
                let line = String(decoding: $0, as: UTF8.self)
                return line.hasPrefix("got") ? line : nil
            }
        }.value
    }

    @Test func takesTheFirstLineItKnows() async {
        #expect(await ask("read a; echo hello; read b; echo got $a $b; exec sleep 60") == "got one two")
    }

    @Test func aToolThatQuitsOrHangsGivesNothing() async {
        #expect(await ask("exit 1") == nil)
        #expect(await ask("exec sleep 60", limit: .seconds(1)) == nil)
    }
}

/// Which services were asked, from whichever thread.
private final class Asked: @unchecked Sendable {
    private let lock = NSLock()
    private var services: [Service] = []
    func add(_ service: Service) { lock.withLock { services.append(service) } }
    func count(_ service: Service) -> Int { lock.withLock { services.filter { $0 == service }.count } }
}
