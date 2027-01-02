import AppKit
import ConsoleKit

/// A service that tells how much of its plan is used. Console asks the tool the user installed, which signs in by
/// itself, so Console never sees a key or goes online. Asking uses none of the plan.
enum Service: String, CaseIterable, Sendable {
    case claude = "Claude"
    case codex = "Codex"

    enum Answer: Equatable, Sendable {
        case plan(Plan)
        /// Not installed, signed out, or paid by use, so there are no limits.
        case none
        case failed
    }

    func ask() -> Answer {
        guard let tool else { return .none }
        return Command.ask(
            tool, arguments, lines: lines, folders: Self.folders, environment: ["DISABLE_AUTOUPDATER": "1"],
            answer: read) ?? .failed
    }

    // MARK: Finding it

    private var tool: String? {
        let found = Self.folders.map { "\($0)/\(rawValue.lowercased())" }.first(where: Self.canRun)
        return found ?? (self == .codex ? Self.insideChatGPT : nil)
    }

    /// Where their installers put them. Apps don't get the Terminal's own list.
    private static let folders = {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin"]
            + [".claude/local", ".bun/bin", ".volta/bin", ".npm-global/bin"].map { "\(home)/\($0)" }
    }()

    /// The ChatGPT app comes with Codex.
    private static var insideChatGPT: String? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.codex")
            .map { $0.path + "/Contents/Resources/codex-cli/bin/codex" }.flatMap { canRun($0) ? $0 : nil }
    }

    private static func canRun(_ path: String) -> Bool { FileManager.default.isExecutableFile(atPath: path) }

    // MARK: Asking it

    private var arguments: [String] {
        switch self {
        // Without the user's plugins, hooks and servers, which would all start too, and without saving a chat.
        case .claude:
            [
                "-p", "--safe-mode", "--no-session-persistence", "--verbose", "--input-format", "stream-json",
                "--output-format", "stream-json",
            ]
        case .codex: ["app-server"]
        }
    }

    private var lines: [String] {
        switch self {
        case .claude: [#"{"type":"control_request","request_id":"limits","request":{"subtype":"get_usage"}}"#]
        case .codex:
            [
                #"{"id":1,"method":"initialize","params":{"clientInfo":{"name":"console","title":"Console","version":"1"}}}"#,
                #"{"method":"initialized"}"#,
                #"{"id":2,"method":"account/rateLimits/read"}"#,
            ]
        }
    }

    // MARK: Reading its answer

    /// Nil for a line that isn't the answer.
    func read(_ line: Data) -> Answer? {
        switch self {
        case .claude: (try? JSONDecoder().decode(ClaudeReply.self, from: line))?.answer
        case .codex: (try? JSONDecoder().decode(CodexReply.self, from: line))?.answer
        }
    }
}

private struct ClaudeReply: Decodable {
    let response: Response

    struct Response: Decodable {
        let request_id: String
        let response: Report?
    }
    struct Report: Decodable {
        let rate_limits_available: Bool
        let rate_limits: Windows?
    }
    struct Windows: Decodable {
        let five_hour: Window?
        let seven_day: Window?
    }
    struct Window: Decodable {
        let utilization: Double?
        let resets_at: String?

        func limit(minutes: Int) -> Plan.Limit? {
            utilization.map { .init(used: $0 / 100, minutes: minutes, resets: resets_at.flatMap(Self.date)) }
        }

        private static func date(_ text: String) -> Date? {
            (try? Date(text, strategy: .iso8601))
                ?? (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
        }
    }

    var answer: Service.Answer? {
        guard response.request_id == "limits" else { return nil }
        guard let report = response.response else { return .failed }
        guard report.rate_limits_available else { return Service.Answer.none }
        guard let windows = report.rate_limits else { return .failed }
        let limits = [windows.five_hour?.limit(minutes: 5 * 60), windows.seven_day?.limit(minutes: 7 * 24 * 60)]
        return Plan(limits.compactMap(\.self)).map { .plan($0) } ?? Service.Answer.none
    }
}

private struct CodexReply: Decodable {
    let id: Int
    let result: Result?
    let error: Failure?

    struct Result: Decodable { let rateLimits: Windows }
    struct Windows: Decodable {
        let primary: Window?
        let secondary: Window?
    }
    /// Either one can be the week's, so what it is comes from how long it lasts.
    struct Window: Decodable {
        let usedPercent: Double
        let windowDurationMins: Int?
        let resetsAt: Double?

        var limit: Plan.Limit? {
            windowDurationMins.map {
                .init(used: usedPercent / 100, minutes: $0, resets: resetsAt.map(Date.init(timeIntervalSince1970:)))
            }
        }
    }
    struct Failure: Decodable {
        let code: Int
        /// What it says when nobody is signed in with a plan, and not when it's offline.
        static let signedOut = -32600
    }

    var answer: Service.Answer? {
        guard id == 2 else { return nil }
        if let windows = result?.rateLimits {
            return Plan([windows.primary, windows.secondary].compactMap { $0?.limit }).map { .plan($0) }
                ?? Service.Answer.none
        }
        return error?.code == Failure.signedOut ? Service.Answer.none : .failed
    }
}
