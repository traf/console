import Foundation

/// Changes it the way System Settings does, in the same order: save the preference, which the desktop's menu bar
/// follows, then tell the window server and everyone else. Any one alone leaves the menu bar where it was.
enum MenuBar {
    private typealias Connection = @convention(c) () -> Int32
    private typealias Setter = @convention(c) (Int32, Bool) -> Int32

    private static var key: CFString { "_HIHideMenuBar" as CFString }
    private static let connection = symbol("SLSMainConnectionID", as: Connection.self)
    private static let setter = symbol("SLSSetMenuBarAutohideEnabled", as: Setter.self)

    @Sendable static func setHidden(_ hidden: Bool) {
        guard let connection, let setter else { return }
        CFPreferencesSetValue(
            key, hidden as CFBoolean, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        guard synchronize() else { return }
        _ = setter(connection(), hidden)
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name("AppleInterfaceMenuBarHidingChangedNotification"), object: nil, userInfo: nil,
            deliverImmediately: true)
    }

    @Sendable static func isHidden() -> Bool {
        _ = synchronize()
        let value = CFPreferencesCopyValue(
            key, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return value as? Bool ?? false
    }

    /// Saves what's changed here, and picks up what changed elsewhere.
    private static func synchronize() -> Bool {
        CFPreferencesSynchronize(kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }

    private static func symbol<Function>(_ name: String, as type: Function.Type) -> Function? {
        guard let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
            let symbol = dlsym(library, name)
        else { return nil }
        return unsafeBitCast(symbol, to: type)
    }
}
