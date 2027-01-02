import AppKit
import ConsoleKit
import Foundation
import Network

/// What `Phone` needs of the relay, so tests can stand in for it.
@MainActor
protocol PhoneLine: AnyObject {
    func start(in room: Room)
    func stop()
    func send(_ data: Data, to phone: UInt32)
    func close(_ phone: UInt32)
    /// Leads whoever asks for the code to this room, for that long. Not at all when it's zero.
    func list(_ code: Data, for seconds: UInt32)
    /// That one is linked, so the relay keeps it over strangers.
    func know(_ phone: UInt32)
    /// Calls again now, if it's waiting to.
    func hurry()
}

/// This Mac's line to the relay. It calls out, so nothing on the network can call in, and calls again whenever the line
/// drops, the Mac wakes or the network changes.
@MainActor
final class Relay: PhoneLine {
    enum Event: Equatable {
        case connected, disconnected
        /// About one phone, by the number the relay gave it.
        case opened(UInt32), received(UInt32, Data), closed(UInt32)
    }

    /// The first byte of what goes to and from the relay, the same as in `room.js`.
    private enum Kind {
        static let opened: UInt8 = 1, data: UInt8 = 2, closed: UInt8 = 3, listed: UInt8 = 4, known: UInt8 = 5
    }
    private static let head = 5
    private static let pingEvery = Duration.seconds(30)
    private static let pongWithin = Duration.seconds(10)
    private static let retries: ClosedRange<Double> = 1...60

    private let server: URL
    private let heard: @MainActor (Event) -> Void
    private var line: URLSessionWebSocketTask?
    private var running: Task<Void, Never>?
    private var waiting: Task<Void, Never>?
    private var wake: (any NSObjectProtocol)?
    private var network: NWPathMonitor?
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()

    init(server: URL, heard: @escaping @MainActor (Event) -> Void) {
        self.server = server
        self.heard = heard
    }

    /// Stays on the line until `stop`.
    func start(in room: Room) {
        stop()
        running = Task { [weak self] in
            var pause = Self.retries.lowerBound
            while !Task.isCancelled {
                guard let self else { return }
                if await self.stay(in: room) { pause = Self.retries.lowerBound }
                guard !Task.isCancelled else { return }
                // Not all at once, when it was the relay that went.
                let seconds = pause * .random(in: 0.5...1)
                let wait: Task<Void, Never> = Task { try? await Task.sleep(for: .seconds(seconds)) }
                self.waiting = wait
                await wait.value
                pause = min(pause * 2, Self.retries.upperBound)
            }
        }
        wake = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.hurry(drop: true) } }
        let network = NWPathMonitor()
        network.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else { return }
            Task { @MainActor in self?.hurry(drop: false) }
        }
        network.start(queue: .main)
        self.network = network
    }

    func stop() {
        running?.cancel()
        waiting?.cancel()
        line?.cancel(with: .normalClosure, reason: nil)
        network?.cancel()
        if let wake { NSWorkspace.shared.notificationCenter.removeObserver(wake) }
        (running, waiting, line, network, wake) = (nil, nil, nil, nil, nil)
    }

    func send(_ data: Data, to phone: UInt32) { send(Kind.data, phone, data) }
    func close(_ phone: UInt32) { send(Kind.closed, phone, Data()) }
    func list(_ code: Data, for seconds: UInt32) { send(Kind.listed, seconds, code) }
    func know(_ phone: UInt32) { send(Kind.known, phone, Data()) }
    func hurry() { hurry(drop: false) }

    private func send(_ kind: UInt8, _ number: UInt32, _ data: Data) {
        let frame = Data([kind]) + withUnsafeBytes(of: number.bigEndian) { Data($0) } + data
        // In the order they're sent. A failure ends the line, which `stay` hears about.
        line?.send(.data(frame)) { _ in }
    }

    /// Tries again now rather than after the pause. A line from before sleep is dead, but can take minutes to notice.
    private func hurry(drop: Bool) {
        if drop { line?.cancel() }
        waiting?.cancel()
    }

    /// Connects and passes on what's heard until the line drops. True if it ever got through.
    private func stay(in room: Room) async -> Bool {
        var request = URLRequest(url: server.appending(path: "link/\(room.name.hex)"))
        request.setValue("Bearer \(room.secret.bytes.hex)", forHTTPHeaderField: "Authorization")
        let line = session.webSocketTask(with: request)
        self.line = line
        line.resume()
        var isThrough = false
        // Beside the listening below: a phone can speak first, and macOS holds back answers until that's been heard.
        let pings = Task {
            while !Task.isCancelled {
                guard await Self.answers(line) else { return line.cancel() }
                if !isThrough, self.line === line {
                    isThrough = true
                    heard(.connected)
                }
                try? await Task.sleep(for: Self.pingEvery, tolerance: Self.pongWithin)
            }
        }
        defer { pings.cancel() }
        while !Task.isCancelled, self.line === line, let message = try? await line.receive() {
            if case .data(let data) = message, self.line === line { hear(data) }
        }
        line.cancel()
        // After `stop`, there's nobody left to tell.
        if self.line === line { heard(.disconnected) }
        return isThrough
    }

    private func hear(_ data: Data) {
        guard data.count >= Self.head else { return }
        let phone = data.dropFirst().prefix(4).reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        switch data.first {
        case Kind.opened: heard(.opened(phone))
        case Kind.data: heard(.received(phone, Data(data.dropFirst(Self.head))))
        case Kind.closed: heard(.closed(phone))
        default: break
        }
    }

    private nonisolated static func answers(_ line: URLSessionWebSocketTask) async -> Bool {
        let once = Once()
        return await withCheckedContinuation { continuation in
            // A line that's cancelled may answer twice, or never, so the time running out is an answer too.
            let timeout = Task {
                try await Task.sleep(for: pongWithin)
                line.cancel()
                once.run { continuation.resume(returning: false) }
            }
            line.sendPing { error in
                timeout.cancel()
                once.run { continuation.resume(returning: error == nil) }
            }
        }
    }
}

private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var isDone = false

    func run(_ work: () -> Void) {
        let isFirst = lock.withLock {
            defer { isDone = true }
            return !isDone
        }
        if isFirst { work() }
    }
}
