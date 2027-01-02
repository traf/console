import ConsoleKit
import Foundation
import ServiceManagement
import StimSupport

@MainActor
protocol StimPlusConnection: AnyObject {
    var onDisconnect: (() -> Void)? { get set }
    var permission: Permission { get }
    /// Registers the helper. False when macOS is holding it for the user's permission.
    func prepare() async throws -> Bool
    func start() async throws
    func stop() async throws
}

@MainActor
final class StimPlus: StimPlusConnection {
    private let service = SMAppService.daemon(plistName: StimService.plist)
    private var connection: NSXPCConnection?
    private var heartbeat: Task<Void, Never>?
    private var restorationNeeded = false
    private var activity: NSObjectProtocol?
    var onDisconnect: (() -> Void)?

    /// Keeps the helper registered where Console is now, so it can turn sleep back on after a crash or restart even
    /// if Stim+ isn't switched on again.
    init() {
        Task { [service] in await Registration.follow(service, id: "stimHelper") }
    }

    let permission = Permission.backgroundActivity {
        SMAppService.daemon(plistName: StimService.plist).status == .enabled
    }

    func prepare() async throws -> Bool {
        _ = try StimService.requirement(identifier: StimService.helperIdentifier)
        await Registration.follow(service, id: "stimHelper")
        // macOS calls a helper it has never seen not found rather than not registered, so both register. One still
        // waiting for the user refuses with "Operation not permitted", and its status can take a moment to say so.
        if isUnregistered {
            try? service.register()
            for _ in 0..<10 where isUnregistered { try? await Task.sleep(for: .milliseconds(200)) }
        }
        switch service.status {
        case .enabled: return true
        case .requiresApproval: return false
        default: throw Problem("Stim+ couldn’t start. Try again")
        }
    }

    private var isUnregistered: Bool { service.status == .notRegistered || service.status == .notFound }

    private func connect() throws -> NSXPCConnection {
        let connection = NSXPCConnection(machServiceName: StimService.name, options: .privileged)
        connection.setCodeSigningRequirement(try StimService.requirement(identifier: StimService.helperIdentifier))
        connection.remoteObjectInterface = NSXPCInterface(with: StimServiceProtocol.self)
        connection.invalidationHandler = { [weak self, weak connection] in
            Task { @MainActor in
                guard let self, let connection, self.connection === connection else { return }
                self.connection = nil
                self.endRenewal()
                if self.restorationNeeded { self.onDisconnect?() }
            }
        }
        connection.interruptionHandler = { [weak connection] in connection?.invalidate() }
        self.connection = connection
        connection.resume()
        return connection
    }

    func start() async throws {
        let connection = try connect()
        restorationNeeded = true
        // Older installed helpers must never enable an unbounded session.
        do {
            try await request(connection) { proxy, reply in
                proxy.leaseVersion { version in
                    reply.finish(version == StimService.leaseVersion ? nil : Self.outdated)
                }
            }
        } catch let problem as Problem
            where [Self.outdated, Self.silent].map(\.message).contains(problem.message)
            && self.connection === connection
        {
            // A helper left from another version of Console, or one macOS won't start: replace it with this one's.
            restorationNeeded = false
            connection.invalidate()
            self.connection = nil
            await Registration.renew(service)
            throw Problem("Stim+ was updating. Try again")
        }
        guard self.connection === connection else { throw Self.message("Stim+ quit unexpectedly") }
        try await request(connection) { proxy, reply in
            proxy.setEnabled(true) { reply.finish($0.map(Self.message)) }
        }
        guard self.connection === connection else { throw Self.message("Stim+ quit unexpectedly") }
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Renew the user’s Stim+ session")
        heartbeat = Task { [weak self, weak connection] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(StimService.renewalInterval)) } catch { return }
                guard let self, let connection, self.connection === connection else { return }
                do {
                    try await self.request(connection) { proxy, reply in
                        proxy.renew { reply.finish($0.map(Self.message)) }
                    }
                } catch {
                    guard !Task.isCancelled else { return }
                    connection.invalidate()
                    return
                }
            }
        }
    }

    func stop() async throws {
        endRenewal()
        guard restorationNeeded else { return }
        let connection = try self.connection ?? connect()
        try await request(connection) { proxy, reply in
            proxy.setEnabled(false) { reply.finish($0.map(Self.message)) }
        }
        restorationNeeded = false
        if self.connection === connection { self.connection = nil }
        connection.invalidate()
    }

    private func endRenewal() {
        heartbeat?.cancel(); heartbeat = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity); self.activity = nil }
    }

    private func request(
        _ connection: NSXPCConnection,
        send: (StimServiceProtocol, Response) -> Void
    ) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let reply = Response(continuation)
            let proxy = connection.remoteObjectProxyWithErrorHandler { reply.finish($0) } as? StimServiceProtocol
            guard let proxy else { reply.finish(Self.message("Couldn’t reach Stim+")); return }
            send(proxy, reply)
            Task {
                // A helper that's running answers within milliseconds.
                try? await Task.sleep(for: .seconds(3))
                reply.finish(Self.silent)
            }
        }
    }

    nonisolated private static func message(_ text: String) -> Problem { Problem(text) }
    nonisolated private static let outdated = Problem("Stim+ is out of date")
    nonisolated private static let silent = Problem("Stim+ didn’t answer")

}

private final class Response: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?
    init(_ continuation: CheckedContinuation<Void, Error>) { self.continuation = continuation }
    @discardableResult func finish(_ error: Error?) -> Bool {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        guard let pending else { return false }
        if let error { pending.resume(throwing: error) } else { pending.resume() }
        return true
    }
}
