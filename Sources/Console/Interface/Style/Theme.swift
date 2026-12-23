import AppKit
import SwiftUI

/// Every design value in the panel. Views use these tokens only, never raw numbers or colors.
/// One spacing rhythm (`Space.inset`) runs through the panel, the grid and the cards.
enum Theme {
    enum Space {
        /// From the panel's edge to its cards.
        static let edge: CGFloat = 16
        /// The rhythm: card padding and the gap between blocks inside a card.
        static let inset: CGFloat = 12
        /// Between cards side by side and stacked, a little tighter than the inset so cards read as one group.
        static let gap: CGFloat = 8
        /// Inside a row: icon to text, badge and notice padding.
        static let compact: CGFloat = 8
        /// Between controls side by side, such as the header's badge and buttons.
        static let cluster: CGFloat = 8
        /// Between an icon and its label inside a badge.
        static let tight: CGFloat = 4
        /// Between lines of one text block, such as a title and its detail.
        static let lines: CGFloat = 2
        /// Between sections, so a title sits clearly closer to its own cards than to the ones above.
        static let section: CGFloat = 24
    }

    enum Size {
        static let panel: CGFloat = 360
        /// The panel's tallest, so it fits under the menu bar on the smallest Mac screens; content past it scrolls.
        static let panelMaxHeight: CGFloat = 520
        static let menuBarIcon: CGFloat = 18
        /// The badge on the menu bar icon while something runs, and the gap cut around it.
        static let menuBarBadge: CGFloat = 8
        static let menuBarGap: CGFloat = 1
        /// Room to the logo's right, so the badge can sit a little beyond its corner. Always there, so the icon
        /// never changes width.
        static let menuBarOverhang: CGFloat = 2
        /// Between floating windows, and from them to the screen's edge.
        static let margin: CGFloat = 8
        static let icon: CGFloat = 20
        /// A row's content: a title over a one-line detail. Rows without a detail keep the height, so all match.
        static let row: CGFloat = 32
        static let glyph: CGFloat = 16
        static let mark: CGFloat = 12
        /// An info popover's text.
        static let info: CGFloat = 220
        /// Header row, its badge and icon buttons.
        static let control: CGFloat = 28
        /// The header's band: the edge above its control row, and a section's gap below before the first section.
        /// Content fades out across it.
        static let header = Space.edge + control + Space.section
        /// Small buttons inside a row, such as a notice's fix.
        static let chip: CGFloat = 20
        /// The native mini switch's width, measured; trailing badges match it so rows line up.
        static let switchWidth: CGFloat = 36
        /// The icon beside a section label.
        static let labelIcon: CGFloat = 10
        /// Every card's height: the width of one of three side by side, so readings are square.
        static let card = (panel - 2 * Space.edge - 2 * Space.gap) / 3
        /// Cards side by side in a section's grid.
        static let columns = 2
        static let line: CGFloat = 1
        /// The permission guide: the card's beak, its gap from what it points at, and the ring's stroke.
        static let beak: CGFloat = 10
        static let drop: CGFloat = 4
        static let ring: CGFloat = 2
    }

    /// The panel takes macOS's corner. Cards keep their own: strict concentric (16 − 16 = 0) would be square,
    /// and a smaller panel padding to fix that feels cramped. Anything nested inside a card is concentric with it.
    enum Radius {
        /// macOS's own corner for menu bar windows. The system draws the panel's shadow and rim from this shape,
        /// so the panel must match it exactly.
        static let panel: CGFloat = 16
        /// Anything inset once from the panel edge: cards, notices, header buttons.
        static let inset: CGFloat = 10
    }

    /// The shapes for each radius, so views never build their own.
    enum Shape {
        static let panel = RoundedRectangle(cornerRadius: Radius.panel)
        static let inset = RoundedRectangle(cornerRadius: Radius.inset)
    }

    /// Every color follows macOS's light or dark mode. Dark is black glass; light is the same system inverted
    /// in tone: a soft grey panel with white raised surfaces. Either way raised surfaces sit a step lighter
    /// than the panel, never darker. The only colors are the native switch and the menu bar badge.
    enum Palette {
        static let line = Color(nsColor: .separatorColor)
        /// The menu bar badge: a deep yellow while Stim keeps the Mac awake, red for Stim+.
        static let badgeOn = NSColor(srgbRed: 1, green: 0.72, blue: 0, alpha: 1)
        static let badgeStrong = NSColor.systemRed
        /// How far a text link fades on hover.
        static let linkHover = 0.8
        /// Solid label color (white in dark, black in light): the "on" signal and filled buttons.
        static let on = Color(nsColor: .labelColor)
        /// Text on a filled `on` button.
        static let onText = adaptive(dark: .black, light: .white)
        /// Native switch tint: system green, the one color in the panel, only on a switch that is on.
        static let switchOn = Color(nsColor: .systemGreen)
        /// Native Liquid Glass washes out text on black, so surfaces are drawn: a gradient with a light top edge.
        /// The panel is translucent over `Backdrop`, so the wallpaper shows through, and raised surfaces are a
        /// white tint over it, which keeps them a step lighter than the panel whatever is behind.
        static let panel = Glass(dark: (tone(0.02, 0.64), tone(0, 0.72)), light: (tone(0.96, 0.56), tone(0.94, 0.64)))
        static let glass = Glass(dark: (tone(1, 0.06), tone(1, 0.04)), light: (tone(1, 0.72), tone(1, 0.64)))
        static let glassHover = Glass(dark: (tone(1, 0.08), tone(1, 0.06)), light: (tone(1, 0.8), tone(1, 0.72)))
        static let glassOn = Glass(dark: (tone(1, 0.12), tone(1, 0.08)), light: (tone(1, 0.96), tone(1, 0.92)))
        /// A row under the pointer: a faint tint, like a native list row.
        static let rowHover = adaptive(dark: NSColor(white: 1, alpha: 0.04), light: NSColor(white: 0, alpha: 0.04))
        /// The wash inside the permission guide's ring.
        static let mark = adaptive(dark: NSColor(white: 1, alpha: 0.08), light: NSColor(white: 0, alpha: 0.04))
        static let sheen = adaptive(dark: NSColor(white: 1, alpha: 0.08), light: NSColor(white: 0, alpha: 0.04))
        /// A surface's edge: lit from above in dark, a fine shadow line in light.
        static let edgeTop = adaptive(dark: NSColor(white: 1, alpha: 0.16), light: NSColor(white: 0, alpha: 0.08))
        static let edgeBottom = adaptive(dark: NSColor(white: 1, alpha: 0.04), light: NSColor(white: 0, alpha: 0.12))

        /// A grey (0 black, 1 white) at an opacity.
        static func tone(_ white: CGFloat, _ alpha: CGFloat) -> NSColor { NSColor(white: white, alpha: alpha) }

        /// One color per appearance, resolved by macOS as the appearance changes.
        static func adaptive(dark: NSColor, light: NSColor) -> Color {
            Color(
                nsColor: NSColor(name: nil) { appearance in
                    appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
                })
        }
    }

    /// A surface: its fill's top and bottom color in each appearance.
    struct Glass {
        let dark: (top: NSColor, bottom: NSColor)
        let light: (top: NSColor, bottom: NSColor)

        var fill: LinearGradient {
            LinearGradient(
                colors: [
                    Palette.adaptive(dark: dark.top, light: light.top),
                    Palette.adaptive(dark: dark.bottom, light: light.bottom),
                ],
                startPoint: .top, endPoint: .bottom)
        }

        var edge: LinearGradient {
            LinearGradient(colors: [Palette.edgeTop, Palette.edgeBottom], startPoint: .top, endPoint: .bottom)
        }
    }

    /// Geist for text, Geist Mono for labels and badges (both bundled in `Resources/Fonts`). Shortcuts
    /// use the system face, which draws ⌘ and the other key symbols.
    enum Typeface {
        static let label = geist("Geist Mono", size: 10, weight: 500)
        static let labelTracking: CGFloat = 0.8
        static let title = geist("Geist", size: 13, weight: 500)
        static let detail = geist("Geist", size: 12, weight: 400)
        /// The permission guide's current step, the one thing to read.
        static let step = geist("Geist", size: 18, weight: 500)
        /// Live numbers: monospaced so digits don't shift as they change.
        static let value = geist("Geist Mono", size: 12, weight: 400)
        static let key = Font.system(size: 11, weight: .medium)

        /// Geist ships as variable fonts, which ignore SwiftUI's `.weight()`; set the weight axis directly.
        private static func geist(_ family: String, size: CGFloat, weight: Int) -> Font {
            let wght = NSNumber(value: 0x7767_6874)  // 'wght'
            let descriptor = NSFontDescriptor(fontAttributes: [.family: family, .variation: [wght: weight]])
            return Font(NSFont(descriptor: descriptor, size: size) ?? .systemFont(ofSize: size))
        }
    }

    enum Motion {
        static let toggle = Animation.spring(response: 0.28, dampingFraction: 0.8)
        /// Long enough to see a switch move before the panel closes.
        static let settle = Duration.milliseconds(280)
        static let press = Animation.easeOut(duration: 0.12)
        /// Anything answering the pointer arriving or leaving: cards, rows, buttons. One speed app-wide.
        static let hover = Animation.easeOut(duration: 0.08)
        static let page = Animation.smooth(duration: 0.32)
        static let sweep = Animation.easeOut(duration: 0.56)
        /// The same sweep repeating while something is under way.
        static let shimmer = Animation.easeInOut(duration: 1.2).repeatForever(autoreverses: false)
        /// A live reading moving to its next value.
        static let reading = Animation.smooth(duration: 0.4)
        /// Text rolling to its new content.
        static let text = Animation.smooth(duration: 0.32)
        static let appear: TimeInterval = 0.12
        static let pressScale: CGFloat = 0.96
        /// The permission guide's card gliding to its next target, and the mark drawing the eye.
        static let glide: TimeInterval = 0.32
        static let pulse = Animation.easeInOut(duration: 0.8).repeatForever(autoreverses: true)
        /// How long the pointer rests on an info icon before it explains, so passing over it shows nothing.
        static let hoverIntent = Duration.milliseconds(80)
        /// How long the guide's example switch rests before flipping.
        static let example = Duration.milliseconds(1200)
        /// The sheen band's width, as a share of the card, and its tilt from vertical, like light raking across.
        static let sheenWidth: CGFloat = 0.8
        static let sheenAngle: Double = 24
    }
}

extension View {
    /// Any text whose content changes: it rolls to the new characters with the native numeric text
    /// transition instead of swapping instantly.
    func textTransition<Value: Equatable>(_ value: Value) -> some View {
        contentTransition(.numericText()).animation(Theme.Motion.text, value: value)
    }

    /// Black glass behind the view in `shape`, with its light top edge.
    func glass(_ glass: Theme.Glass, in shape: some InsettableShape) -> some View {
        background(shape.fill(glass.fill))
            .overlay(shape.strokeBorder(glass.edge, lineWidth: Theme.Size.line))
    }
}
