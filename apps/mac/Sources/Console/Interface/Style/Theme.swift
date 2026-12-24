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
        static let panelMaxHeight: CGFloat = 528
        /// The button that picks live video's shape, wide enough for the longest one.
        static let ratio: CGFloat = 48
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
        /// The page beside the panel, and how small it's drawn: a desktop window 1280 wide.
        static let peek = CGSize(width: 640, height: 400)
        static let peekZoom: CGFloat = 0.5
        /// An info popover's text.
        static let info: CGFloat = 220
        /// Header row, its badge and icon buttons.
        static let control: CGFloat = 28
        /// The header's band: the edge above its control row, and a section's gap below before the first section.
        /// Content fades out across it.
        static let header = Space.edge + control + Space.section
        /// Content fades out across this at the bottom while there's more below.
        static let footer: CGFloat = 80
        /// Small buttons inside a row, such as a notice's fix.
        static let chip: CGFloat = 20
        /// The native mini switch's width, measured; trailing badges match it so rows line up.
        static let switchWidth: CGFloat = 36
        /// A tiny picture of a switch, beside the name of its color, and its knob.
        static let switchMark = CGSize(width: 22, height: 10)
        static let switchKnob = CGSize(width: 12, height: 8)
        /// A dropdown's list.
        static let dropdown: CGFloat = 160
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
        /// Inside something with the inset corner, a tight space in from it.
        static let nested = inset - Space.tight
        static let mark: CGFloat = 2
        /// Added to live video's corners at its fastest.
        static let swell: CGFloat = 48
    }

    /// The shapes for each radius, so views never build their own.
    enum Shape {
        static let panel = RoundedRectangle(cornerRadius: Radius.panel)
        static let inset = RoundedRectangle(cornerRadius: Radius.inset)
        static let nested = RoundedRectangle(cornerRadius: Radius.nested)
        /// A picture of a shape, at the size of a mark.
        static let mark = RoundedRectangle(cornerRadius: Radius.mark)
    }

    /// Every color follows macOS's light or dark mode. Dark is black glass; light is the same system inverted
    /// in tone: a soft grey panel with white raised surfaces. Either way raised surfaces sit a step lighter
    /// than the panel, never darker. The only colors are the native switch (`ToggleColor`) and the menu bar badge.
    enum Palette {
        static let line = Color(nsColor: .separatorColor)
        /// The menu bar badge: a deep yellow while Stim keeps the Mac awake, red for Stim+.
        static let badgeOn = NSColor(srgbRed: 1, green: 0.72, blue: 0, alpha: 1)
        static let badgeStrong = NSColor.systemRed
        /// Behind a section being dragged, so what it passes over doesn't show through.
        static let lifted = Material.ultraThin
        /// A switch's knob, in light and dark.
        static let knob = Color.white
        /// What shows through a mask.
        static let mask = Color.black
        /// Behind live video, until there's a picture.
        static let video = NSColor.black
        /// The blur macOS uses under its own menu bar windows.
        static let blur = NSVisualEffectView.Material.popover
        /// Sections behind the one being dragged.
        static let behind = 0.48
        /// A link in a line of text, until hovered. The secondary color comes out too dark over the panel's blur.
        static let link = 0.72
        /// Solid label color (white in dark, black in light): the "on" signal and filled buttons.
        static let on = Color(nsColor: .labelColor)
        /// Text on a filled `on` button.
        static let onText = adaptive(dark: .black, light: .white)
        /// Native Liquid Glass washes out text on black, so surfaces are drawn: a gradient with a light top edge.
        /// The panel is translucent over `Backdrop`, so the wallpaper shows through, and raised surfaces are a
        /// white tint over it, which keeps them a step lighter than the panel whatever is behind.
        static let panel = Glass(dark: (tone(0.02, 0.64), tone(0, 0.72)), light: (tone(0.96, 0.56), tone(0.94, 0.64)))
        static let glass = Glass(dark: (tone(1, 0.06), tone(1, 0.04)), light: (tone(1, 0.72), tone(1, 0.64)))
        static let glassHover = Glass(dark: (tone(1, 0.08), tone(1, 0.06)), light: (tone(1, 0.8), tone(1, 0.72)))
        static let glassOn = Glass(dark: (tone(1, 0.12), tone(1, 0.08)), light: (tone(1, 0.96), tone(1, 0.92)))
        /// Something to type into: sunk into its card, so darker than it, with the light catching its bottom edge.
        static let well = Glass(
            dark: (tone(0, 0.2), tone(0, 0.12)), light: (tone(0, 0.04), tone(0, 0.02)),
            edge: (
                adaptive(dark: NSColor(white: 0, alpha: 0.24), light: NSColor(white: 0, alpha: 0.12)),
                adaptive(dark: NSColor(white: 1, alpha: 0.12), light: NSColor(white: 0, alpha: 0.04))
            ))
        /// Over other cards, so solid.
        static let glassRaised = Glass(dark: (tone(0.16, 1), tone(0.12, 1)), light: (tone(1, 1), tone(0.98, 1)))
        /// A row under the pointer: a faint tint, like a native list row.
        static let rowHover = adaptive(dark: NSColor(white: 1, alpha: 0.04), light: NSColor(white: 0, alpha: 0.04))
        /// The wash inside the permission guide's ring, and behind a dropdown's choice under the pointer.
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

    /// A surface: its fill's top and bottom color in each appearance, and its edge's.
    struct Glass {
        let dark: (top: NSColor, bottom: NSColor)
        let light: (top: NSColor, bottom: NSColor)
        var edge = (top: Palette.edgeTop, bottom: Palette.edgeBottom)

        var fill: LinearGradient {
            LinearGradient(
                colors: [
                    Palette.adaptive(dark: dark.top, light: light.top),
                    Palette.adaptive(dark: dark.bottom, light: light.bottom),
                ],
                startPoint: .top, endPoint: .bottom)
        }

        var rim: LinearGradient {
            LinearGradient(colors: [edge.top, edge.bottom], startPoint: .top, endPoint: .bottom)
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
        /// Live video opening from its card: the edges with further to go, the ones they pull along, and the picture
        /// coming into focus from a little closer.
        static let reach = Spring(duration: 0.28, bounce: 0.28)
        static let trail = Spring(duration: 0.36, bounce: 0.2)
        /// Shares of the way per second at which its corners are roundest.
        static let swellSpeed: CGFloat = 6
        /// The window beside the panel leaving, quicker than it came, and how small it starts and ends.
        static let leave = Spring(duration: 0.18)
        static let peekScale: CGFloat = 0.97
        /// How far along it's solid, so it never lingers half see-through.
        static let peekSolid: CGFloat = 0.5
        /// How long a list ignores clicks once a row has folded away: the next one has moved under the pointer, and a
        /// second click isn't meant for it.
        static let settling = Duration.milliseconds(480)
        /// A dropdown springing open, and how small it starts.
        static let dropdown = Animation.spring(reach)
        static let dropdownScale: CGFloat = 0.8
        static let focus = Spring(duration: 0.24)
        static let zoom: CGFloat = 0.16
        /// The last stretch of the way back, over which it turns into the card.
        static let landing: CGFloat = 0.08
        /// Scrolling while a section is dragged to the panel's edge: each point past it adds this much, up to a limit,
        /// every frame.
        static let edgeScroll: CGFloat = 0.16
        static let edgeStep: CGFloat = 12
        static let frame = Duration.milliseconds(16)
        static let pulse = Animation.easeInOut(duration: 0.8).repeatForever(autoreverses: true)
        static let pulseOpacity = 0.48
        /// How long the pointer rests on an info icon before it explains, so passing over it shows nothing.
        static let hoverIntent = Duration.milliseconds(80)
        /// How long the guide's example switch rests before flipping.
        static let example = Duration.milliseconds(1200)
        /// The sheen band's width and height, as shares of the card, and its tilt from vertical, like light raking across.
        static let sheenWidth: CGFloat = 0.8
        static let sheenHeight: CGFloat = 3
        static let sheenAngle: Double = 24
    }
}

extension View {
    /// As wide as it is tall, such as an icon.
    func square(_ side: CGFloat) -> some View { frame(width: side, height: side) }

    /// Any text whose content changes: it rolls to the new characters with the native numeric text
    /// transition instead of swapping instantly.
    func textTransition<Value: Equatable>(_ value: Value) -> some View {
        contentTransition(.numericText()).animation(Theme.Motion.text, value: value)
    }

    /// Black glass behind the view in `shape`, with its light top edge.
    func glass(_ glass: Theme.Glass, in shape: some InsettableShape) -> some View {
        background(shape.fill(glass.fill))
            .overlay(shape.strokeBorder(glass.rim, lineWidth: Theme.Size.line))
    }
}
