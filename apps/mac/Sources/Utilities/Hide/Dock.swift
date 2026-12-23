import ConsoleKit
import Foundation

/// Asks the Dock itself, with the private calls System Settings makes, so it moves right away and never restarts.
enum Dock {
    private typealias Setter = @convention(c) (DarwinBoolean) -> Void
    private typealias Getter = @convention(c) () -> DarwinBoolean

    private static let setter = PrivateCall.applicationServices("CoreDockSetAutoHideEnabled", as: Setter.self)
    private static let getter = PrivateCall.applicationServices("CoreDockGetAutoHideEnabled", as: Getter.self)

    @Sendable static func setHidden(_ hidden: Bool) { setter?(DarwinBoolean(hidden)) }
    @Sendable static func isHidden() -> Bool { getter?().boolValue ?? false }
}
