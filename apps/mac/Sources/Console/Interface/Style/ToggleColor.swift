import SwiftUI

/// The color of what's on, a switch or a card's icon, picked in settings. The same choices as Color in System Settings, in its order.
enum ToggleColor: String, DropdownChoice {
    /// The color picked in System Settings. For Multicolor, where every app has its own, that's green: `AccentColor` in
    /// `Colors.xcassets`.
    case automatic
    case blue, purple, pink, red, orange, yellow, green, graphite

    static let key = "toggleColor"

    /// For what isn't a view.
    static var picked: ToggleColor { UserDefaults.standard.string(forKey: key).flatMap(ToggleColor.init) ?? .automatic }

    /// For what isn't on this Mac.
    func hex(in appearance: NSAppearance.Name) -> String {
        var hex = ""
        NSAppearance(named: appearance)?.performAsCurrentDrawingAppearance {
            guard let color = nsColor.usingColorSpace(.sRGB) else { return }
            hex = [color.redComponent, color.greenComponent, color.blueComponent].reduce("#") {
                $0 + String(format: "%02x", Int((min(max($1, 0), 1) * 255).rounded()))
            }
        }
        return hex
    }

    /// A new color each time, though it follows macOS either way: SwiftUI redraws only for one it hasn't seen.
    var color: Color { Color(nsColor: self == .automatic ? NSColor(name: nil) { _ in .controlAccentColor } : nsColor) }

    private var nsColor: NSColor {
        switch self {
        case .automatic: .controlAccentColor
        case .blue: .systemBlue
        case .purple: .systemPurple
        case .pink: .systemPink
        case .red: .systemRed
        case .orange: .systemOrange
        case .yellow: .systemYellow
        case .green: .systemGreen
        case .graphite: .systemGray
        }
    }
}

extension View {
    /// Colors everything that's on inside, and follows the choice in settings and in macOS as they change.
    func toggleColor() -> some View { modifier(ToggleTint()) }
}

private struct ToggleTint: ViewModifier {
    @AppStorage(ToggleColor.key) private var choice = ToggleColor.automatic
    @State private var accent = ToggleColor.automatic.color

    func body(content: Content) -> some View {
        content
            .tint(choice == .automatic ? accent : choice.color)
            .onReceive(NotificationCenter.default.publisher(for: NSColor.systemColorsDidChangeNotification)) { _ in
                accent = ToggleColor.automatic.color
            }
    }
}
