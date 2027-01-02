import AppKit
import ConsoleKit
import SwiftUI

/// Light or dark, picked in settings. System follows macOS.
enum Appearance: String, DropdownChoice {
    case system, light, dark

    static let key = "appearance"

    /// For what isn't a view.
    static var picked: Appearance { UserDefaults.standard.string(forKey: key).flatMap(Appearance.init) ?? .system }

    var icon: Icon {
        switch self {
        case .system: .contrast
        case .light: .sun
        case .dark: .moon
        }
    }

    /// Nothing for System, so the window takes macOS's.
    var native: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

extension View {
    /// Gives the window it's in the appearance picked in settings. Only the window, not the app: the menu bar icon has to
    /// match the menu bar.
    func windowAppearance() -> some View { modifier(PickedAppearance()) }
}

private struct PickedAppearance: ViewModifier {
    @AppStorage(Appearance.key) private var choice = Appearance.system

    func body(content: Content) -> some View { content.background(WindowAppearance(choice: choice)) }
}

private struct WindowAppearance: NSViewRepresentable {
    let choice: Appearance

    func makeNSView(context: Context) -> Holder { Holder() }
    func updateNSView(_ view: Holder, context: Context) { view.choice = choice }

    final class Holder: NSView {
        var choice = Appearance.system { didSet { window?.appearance = choice.native } }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.appearance = choice.native
        }
    }
}
