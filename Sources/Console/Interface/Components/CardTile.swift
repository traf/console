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
