import ConsoleKit
import SwiftUI

/// A card that is one big switch, or opens something. On: lighter glass, white icon, native switch in color and a brief
/// sheen as it turns on. Off: resting glass, grey icon.
struct CardTile: View {
    let card: Card
    @State private var sheen = Sheen.end
    @State private var hovering = false
    /// Clicked on, and the panel closes once it is.
    @State private var closing = false
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: toggle) {
            Tile(glyph: card.glyph, title: card.title, detail: card.detail, isOn: card.isOn, hovering: hovering) {
                if !card.opens {
                    CardSwitch(card: card, toggle: toggle)
                } else {
                    HStack(spacing: Theme.Space.cluster) {
                        if let video = card.video { RatioDropdown(video: video) }
                        Icon.expandSimple.square(Theme.Size.glyph).foregroundStyle(.secondary)
                    }
                }
            }
            .overlay(Sheen(position: sheen).clipShape(look.card))
        }
        .buttonStyle(Press())
        .background { if let video = card.video { CardPlace(video: video) } }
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
        // Only after it worked, so an error stays readable, and once the switch has visibly moved.
        .task(id: closing && card.isOn && !card.isBusy) {
            guard closing, card.isOn, !card.isBusy else { return }
            try? await Task.sleep(for: Theme.Motion.settle)
            if !Task.isCancelled { dismiss() }
        }
        .onDisappear { closing = false }
        .accessibilityLabel(card.title)
        .accessibilityValue(card.isOn ? "On" : "Off")
        .accessibilityHint(card.detail)
        .accessibilityAddTraits(.isToggle)
        .accessibilityActions {
            if let video = card.video {
                ForEach(Ratio.allCases, id: \.self) { ratio in Button(ratio.name) { video.ratio = ratio } }
            }
        }
    }

    private func toggle() {
        closing = card.closesPanel && !card.isOn
        card.toggle()
    }
}
