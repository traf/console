import ConsoleKit
import SwiftUI

/// A card's native switch, small, and in the color picked in settings when on. Clicking it or anywhere on its card or
/// row toggles once.
struct CardSwitch: View {
    let card: Card
    /// What clicking does, when it's more than the card's own toggle.
    var toggle: (@MainActor () -> Void)?

    var body: some View {
        Toggle(card.title, isOn: Binding(get: { card.isOn }, set: { _ in (toggle ?? card.toggle)() }))
            .miniSwitch()
            .pointerStyle(card.isBusy ? nil : .link)
            .accessibilityHidden(true)
            .edgeFade()
    }
}

extension Toggle {
    /// The one switch in Console: macOS's own, at its smallest, without its label.
    func miniSwitch() -> some View { toggleStyle(.switch).labelsHidden().controlSize(.mini) }
}
