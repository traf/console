import ConsoleKit
import Foundation

/// Changes it the way System Settings does, in the same order: save the preference, which the desktop's menu bar
/// follows, then tell the window server and everyone else. Any one alone leaves the menu bar where it was.
enum MenuBar {
    private typealias Connection = @convention(c) () -> Int32
    private typealias Setter = @convention(c) (Int32, Bool) -> Int32

    private static var key: CFString { "_HIHideMenuBar" as CFString }
    private static let connection = PrivateCall.skyLight("SLSMainConnectionID", as: Connection.self)
    private static let setter = PrivateCall.skyLight("SLSSetMenuBarAutohideEnabled", as: Setter.self)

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
}
