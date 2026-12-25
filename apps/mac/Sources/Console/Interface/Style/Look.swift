import ConsoleKit
import SwiftUI

/// The panel's theme, picked in settings. All have the same parts; `Theme` holds what they're made of.
enum Look: String, DropdownChoice {
    /// Rounded glass with switches.
    case glass
    /// Square and flat, switches too, with names in Geist Mono.
    case mono
    /// Flat with Glass's corners: icons, switches, lines and readings are made of dots.
    case dot

    static let key = "theme"

    /// For what isn't a view.
    static var picked: Look { UserDefaults.standard.string(forKey: key).flatMap(Look.init) ?? .glass }

    // MARK: Shapes

    var radius: CGFloat { self == .mono ? 0 : Theme.Radius.inset }
    var card: RoundedRectangle { self == .mono ? Theme.Shape.square : Theme.Shape.inset }
    /// Inside a card.
    var nested: RoundedRectangle { self == .mono ? Theme.Shape.square : Theme.Shape.nested }
    var chip: RoundedRectangle { pill(Theme.Size.chip) }
    func pill(_ height: CGFloat) -> RoundedRectangle { self == .mono ? Theme.Shape.square : Theme.Shape.pill(height) }

    // MARK: Sizes

    var cardHeight: CGFloat {
        switch self {
        case .glass: Theme.Size.card
        case .mono: Theme.Mono.card
        case .dot: Theme.Dot.card
        }
    }
    var cardIcon: CGFloat {
        switch self {
        case .glass: Theme.Size.icon
        case .mono: Theme.Size.glyph
        case .dot: Theme.Dot.icon
        }
    }

    // MARK: Surfaces

    var panel: Theme.Glass { self == .glass ? Theme.Palette.panel : Theme.Flat.panel }
    var glass: Theme.Glass { self == .glass ? Theme.Palette.glass : Theme.Flat.glass }
    var glassHover: Theme.Glass { self == .glass ? Theme.Palette.glassHover : Theme.Flat.glassHover }
    var glassOn: Theme.Glass { self == .glass ? Theme.Palette.glassOn : Theme.Flat.glassOn }
    var well: Theme.Glass { self == .glass ? Theme.Palette.well : Theme.Flat.well }
}

extension Look {
    fileprivate var icons: IconStyle {
        switch self {
        case .glass: .round
        case .mono: .square
        case .dot: .dotted
        }
    }
}

extension EnvironmentValues {
    @Entry var look = Look.glass
}

extension View {
    /// Draws everything inside in one theme, icons too.
    func look(_ look: Look) -> some View {
        environment(\.look, look).environment(\.iconStyle, look.icons)
    }

    /// Draws everything inside in the theme picked in settings.
    func pickedLook() -> some View { modifier(PickedLook()) }
}

private struct PickedLook: ViewModifier {
    @AppStorage(Look.key) private var look = Look.glass

    func body(content: Content) -> some View { content.look(look) }
}
