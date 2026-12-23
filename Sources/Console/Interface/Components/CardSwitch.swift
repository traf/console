import ConsoleKit
import SwiftUI

/// A card's native switch, small and green when on. Clicking it or anywhere on its card or row toggles once.
struct CardSwitch: View {
    let card: Card
    /// What clicking does, when it's more than the card's own toggle.
    var toggle: (@MainActor () -> Void)?

    var body: some View {
        Toggle(card.title, isOn: Binding(get: { card.isOn }, set: { _ in (toggle ?? card.toggle)() }))
            .toggleStyle(.switch)
            .labelsHidden()
            .controlSize(.mini)
            .tint(Theme.Palette.switchOn)
            .pointerStyle(card.isBusy ? nil : .link)
            .accessibilityHidden(true)
            .edgeFade()
    }
}
