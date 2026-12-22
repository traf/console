import Foundation
import StimSupport

/// One app connection. Ended sessions reject late enable messages, so a stale reply can never disable sleep again.
final class Session: NSObject, StimServiceProtocol, @unchecked Sendable {
    let id = UUID()
    let power: PowerSession
    private let lock = NSLock()
    private var ended = false
    private var processExit: DispatchSourceProcess?

    init(power: PowerSession) { self.power = power }

    func watchProcess(_ pid: pid_t) {
        let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .global(qos: .utility))
        source.setEventHandler { [weak self] in self?.disconnect() }
        processExit = source
        source.resume()
    }

    func leaseVersion(reply: @escaping @Sendable (Int) -> Void) { reply(StimService.leaseVersion) }

    func setEnabled(_ enabled: Bool, reply: @escaping @Sendable (String?) -> Void) {
        lock.lock(); defer { lock.unlock() }
        guard !enabled || !ended else { reply("The Stim+ connection has ended."); return }
        if !enabled { ended = true }
        power.change(enabled, owner: id, reply: reply)
    }

    func renew(reply: @escaping @Sendable (String?) -> Void) {
        lock.lock(); defer { lock.unlock() }
        guard !ended else { reply("The Stim+ connection has ended."); return }
        power.renew(id, reply: reply)
    }

    func disconnect() {
        lock.lock(); defer { lock.unlock() }
        ended = true
        processExit?.cancel(); processExit = nil
        power.disconnect(id)
    }

    deinit { processExit?.cancel() }
}
