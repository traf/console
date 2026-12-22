import ConsoleKit
import SwiftUI

/// A card that is one big switch. On: lighter glass, white icon, green native switch and a brief sheen as it
/// turns on. Off: resting glass, grey icon.
struct CardTile: View {
    let card: Card
    @State private var sheen = Sheen.end
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: card.toggle) {
            Tile(glyph: card.glyph, title: card.title, detail: card.detail, isOn: card.isOn, hovering: hovering) {
                CardSwitch(card: card)
            }
            .overlay(Sheen(position: sheen).clipShape(Theme.Shape.inset))
        }
        .buttonStyle(Press())
        .disabled(card.isBusy)
        .contextMenu {
            ForEach(card.options.indices, id: \.self) { index in
                Button(card.options[index].title, action: card.options[index].perform)
            }
        }
        .onHover { hovering = $0 }
        .animation(Theme.Motion.toggle, value: card.isOn)
        .animation(Theme.Motion.hover, value: hovering)
        .onChange(of: card.isOn) { _, isOn in
            guard isOn, !reduceMotion else { return }
            sheen = Sheen.start
            withAnimation(Theme.Motion.sweep) { sheen = Sheen.end }
        }
        .accessibilityLabel(card.title)
        .accessibilityValue(card.isOn ? "On" : "Off")
        .accessibilityHint(card.detail)
        .accessibilityAddTraits(.isToggle)
    }
}

/// A tilted band of light crossing the card; `position` runs from `start`, off the leading edge, to `end`, off the
/// trailing edge, in card widths.
private struct Sheen: View {
    let position: CGFloat
    /// Far enough off each side that the tilted band is fully outside the card at rest.
    static let start: CGFloat = -1.2
    static let end: CGFloat = 1.4

    var body: some View {
        GeometryReader { proxy in
            // A soft band, taller than the card so its tilted ends never show, swept left to right.
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0), .init(color: Theme.Palette.sheen, location: 0.5),
                    .init(color: .clear, location: 1),
                ], startPoint: .leading, endPoint: .trailing
            )
            .frame(width: proxy.size.width * Theme.Motion.sheenWidth, height: proxy.size.height * 3)
            .rotationEffect(.degrees(Theme.Motion.sheenAngle))
            .offset(x: position * proxy.size.width, y: -proxy.size.height)
        }
        .allowsHitTesting(false)
    }
}
