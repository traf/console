import AppKit
import ConsoleKit

/// macOS only listens to the app in front about the cursor, and a menu bar panel's app never is. This has it listen to
/// Console too. There's no public way; without it, the cursor just stays an arrow.
@MainActor
enum Cursor {
    private typealias Connection = @convention(c) () -> Int32
    private typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32

    static func allowBehindOtherApps() {
        guard let connection = PrivateCall.skyLight("CGSMainConnectionID", as: Connection.self),
            let setProperty = PrivateCall.skyLight("CGSSetConnectionProperty", as: SetProperty.self)
        else { return Log.panel.error("The cursor can't be changed on this macOS") }
        _ = setProperty(connection(), connection(), "SetsCursorInBackground" as CFString, kCFBooleanTrue)
    }
}
