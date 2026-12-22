import ConsoleKit
import SwiftUI

/// A card's native switch, small and green when on. Clicking it or anywhere on its card or row toggles once.
struct CardSwitch: View {
    let card: Card

    var body: some View {
        Toggle(card.title, isOn: Binding(get: { card.isOn }, set: { _ in card.toggle() }))
            .toggleStyle(.switch)
            .labelsHidden()
            .controlSize(.mini)
            .tint(Theme.Palette.switchOn)
            .pointerStyle(card.isBusy ? nil : .link)
            .accessibilityHidden(true)
            .edgeFade()
    }
}
