import Foundation

/// Asks the Dock itself, with the private calls System Settings makes, so it moves right away and never restarts.
enum Dock {
    private typealias Setter = @convention(c) (DarwinBoolean) -> Void
    private typealias Getter = @convention(c) () -> DarwinBoolean

    private static let setter = symbol("CoreDockSetAutoHideEnabled", as: Setter.self)
    private static let getter = symbol("CoreDockGetAutoHideEnabled", as: Getter.self)

    @Sendable static func setHidden(_ hidden: Bool) { setter?(DarwinBoolean(hidden)) }
    @Sendable static func isHidden() -> Bool { getter?().boolValue ?? false }

    private static func symbol<Function>(_ name: String, as type: Function.Type) -> Function? {
        let path = "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices"
        guard let library = dlopen(path, RTLD_LAZY), let symbol = dlsym(library, name) else { return nil }
        return unsafeBitCast(symbol, to: type)
    }
}
