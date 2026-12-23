import AppKit
import ColorSync
import ConsoleKit

/// Turns one screen all the way up for a while. What it was is saved first, so it comes back even if Console quits
/// halfway. Screens that macOS can't dim, such as many external ones, stay as they are.
@MainActor
final class Brightness {
    /// How bright a screen is, from 0 to 1, by its lasting ID.
    struct Screens {
        let read: @MainActor (String) -> Float?
        /// False when it didn't work.
        let write: @MainActor (String, Float) -> Bool
    }

    private let screens: Screens
    private let defaults: UserDefaults
    private static let key = "flashlight.brightness"

    init(screens: Screens = .real, defaults: UserDefaults = .standard) {
        self.screens = screens
        self.defaults = defaults
    }

    func raise(_ screen: String) {
        // One that couldn't be put back is still the one to go back to.
        restore()
        var saved = saved ?? [:]
        guard let now = screens.read(screen), now < 1 else { return }
        if saved[screen] == nil { saved[screen] = now }
        defaults.set(saved, forKey: Self.key)
        _ = screens.write(screen, 1)
    }

    /// Puts back what was saved, and forgets it once it worked.
    func restore() {
        guard let saved else { return }
        let left = saved.filter { !screens.write($0.key, $0.value) }
        left.isEmpty ? defaults.removeObject(forKey: Self.key) : defaults.set(left, forKey: Self.key)
    }

    private var saved: [String: Float]? { defaults.dictionary(forKey: Self.key) as? [String: Float] }
}

extension Brightness.Screens {
    /// macOS has no public way to do this on Apple silicon. This is what its own brightness keys use.
    static let real: Self = {
        typealias Get = @Sendable @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
        typealias Set = @Sendable @convention(c) (CGDirectDisplayID, Float) -> Int32
        guard let read = PrivateCall.displayServices("DisplayServicesGetBrightness", as: Get.self),
            let write = PrivateCall.displayServices("DisplayServicesSetBrightness", as: Set.self)
        else {
            Log.settings.error("Brightness can't be changed on this macOS")
            return Self(read: { _ in nil }, write: { _, _ in true })
        }
        return Self(
            read: { screen in
                var value: Float = 0
                guard let id = NSScreen.id(of: screen), read(id, &value) == 0 else { return nil }
                return value
            },
            write: { screen, value in NSScreen.id(of: screen).map { write($0, value) == 0 } ?? false })
    }()
}

extension NSScreen {
    /// Stays the same when it's plugged in again, or the Mac restarts.
    var lastingID: String? {
        guard let id = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
            let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue()
        else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }

    /// The one it has now, if it's connected.
    fileprivate static func id(of lasting: String) -> CGDirectDisplayID? {
        screens.first { $0.lastingID == lasting }?
            .deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}
