import ConsoleKit
import Observation

/// A quick mirror and flashlight.
@MainActor
@Observable
public final class Tools: Utility {
    public let name = "Tools"
    public let icon = Icon.toolbox
    private let mirror: Mirror
    private let flashlight: Flashlight

    public convenience init() {
        let brightness = Brightness()
        // In case Console quit without turning the flashlight off.
        brightness.restore()
        self.init(feed: CameraFeed(), permission: .camera, brightness: brightness)
    }

    init(feed: any Feed, permission: Permission, brightness: Brightness) {
        mirror = Mirror(feed: feed, permission: permission)
        flashlight = Flashlight(brightness: brightness)
    }

    public var cards: [Card] {
        var mirror = Card(
            icon: .camera, title: "Mirror", detail: "Live camera preview", isOn: mirror.isOn,
            toggle: { [mirror] in mirror.toggle() })
        mirror.video = self.mirror.video
        var flashlight = Card(
            icon: .torch, title: "Flashlight", detail: "Bright white screen", isOn: flashlight.isOn,
            toggle: { [flashlight] in flashlight.toggle() })
        flashlight.opens = true
        return [mirror, flashlight]
    }

    public var notices: [Notice] { mirror.notices }

    public var isIdle: Bool { !mirror.isOn && !flashlight.isOn }

    public func panelDidOpen() { mirror.prepare() }

    public func shutdown() async throws {
        mirror.end()
        flashlight.turnOff()
    }
}
