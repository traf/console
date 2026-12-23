import Observation

/// Asking for a permission, the same way for every utility: the guide opens, a notice brings it back while
/// waiting, and what the user asked for finishes by itself once access is granted.
@MainActor @Observable
public final class PermissionRequest {
    public let permission: Permission
    private var waiting: Task<Void, Never>?

    /// Cards show as on while waiting; switching one off cancels.
    public var isWaiting: Bool { waiting != nil }

    public init(_ permission: Permission) { self.permission = permission }

    /// Opens the guide and runs `finish` once granted. Asking again only brings the guide back: restarting the
    /// wait would end the old one, which closes the guide it had opened.
    public func ask(then finish: @escaping @MainActor () async -> Void) {
        // Allowed already, perhaps by hand: nothing to walk through.
        guard !permission.isGranted else {
            Task { await finish() }
            return
        }
        permission.request()
        wait(then: finish)
    }

    /// Waits without opening the guide, to pick up an earlier request after Console restarts.
    public func wait(then finish: @escaping @MainActor () async -> Void) {
        guard waiting == nil else { return }
        waiting = Task { [weak self] in
            let granted = await self?.permission.granted() ?? false
            guard let self, !Task.isCancelled else { return }
            self.waiting = nil
            if granted { await finish() }
        }
    }

    public func cancel() {
        waiting?.cancel()
        waiting = nil
    }

    public func notice(then finish: @escaping @MainActor () async -> Void) -> Notice {
        Notice(
            "Needs \(permission.name)",
            fix: .init(permission.granting == .picking ? "Allow" : "Show steps") { [self] in ask(then: finish) })
    }
}
