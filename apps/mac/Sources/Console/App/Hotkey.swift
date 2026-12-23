import AppKit
import Carbon.HIToolbox
import ConsoleKit

/// The keyboard shortcut that opens Console from any app, and closes it again. Carbon's hot keys are still the only way
/// that needs no permission: macOS hands over these keys and nothing else that's typed.
@MainActor @Observable
final class Hotkey {
    private static let key = "hotkey"
    private static let standard = Keys(code: UInt16(kVK_ANSI_C), modifiers: .option)

    /// Nothing when it's turned off.
    var keys: Keys? {
        didSet {
            defaults.set(keys.map { [Int($0.code), Int($0.modifiers.rawValue)] } ?? [], forKey: Self.key)
            register()
        }
    }
    /// While new keys are being typed in settings, so the current ones can be typed too.
    @ObservationIgnored var isPaused = false { didSet { register() } }
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var press: (() -> Void)?
    @ObservationIgnored private var registration: EventHotKeyRef?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.array(forKey: Self.key) as? [Int]
        keys =
            switch saved {
            case nil: Self.standard
            case let saved? where saved.count == 2:
                Keys(code: UInt16(clamping: saved[0]), modifiers: .init(rawValue: UInt(clamping: saved[1])))
            default: nil
            }
    }

    /// Listens for the keys from here on.
    func start(_ press: @escaping () -> Void) {
        self.press = press
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetEventDispatcherTarget(),
            { _, _, hotkey in
                guard let hotkey else { return OSStatus(eventNotHandledErr) }
                MainActor.assumeIsolated { Unmanaged<Hotkey>.fromOpaque(hotkey).takeUnretainedValue().press?() }
                return noErr
            }, 1, &pressed, Unmanaged.passRetained(self).toOpaque(), nil)
        register()
    }

    private func register() {
        if let registration { UnregisterEventHotKey(registration) }
        registration = nil
        guard press != nil, !isPaused, let keys else { return }
        let held: [(NSEvent.ModifierFlags, Int)] = [
            (.control, controlKey), (.option, optionKey), (.shift, shiftKey), (.command, cmdKey),
        ]
        let modifiers = held.filter { keys.modifiers.contains($0.0) }.reduce(0) { $0 | $1.1 }
        let status = RegisterEventHotKey(
            UInt32(keys.code), UInt32(modifiers), EventHotKeyID(signature: 0x434E_534C, id: 1),
            GetEventDispatcherTarget(), 0, &registration)
        if status != noErr { Log.panel.error("Couldn't register the keyboard shortcut: \(status)") }
    }
}
