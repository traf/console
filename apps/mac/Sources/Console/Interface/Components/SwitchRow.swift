import ConsoleKit
import SwiftUI

/// A card's switch as a row: its title, and the switch trailing. The whole row toggles.
struct SwitchRow: View {
    let card: Card

    var body: some View {
        RowButton(title: card.title, action: card.toggle) { _ in CardSwitch(card: card) }
            .disabled(card.isBusy)
            .accessibilityLabel(card.title)
            .accessibilityValue(card.isOn ? "On" : "Off")
            .accessibilityAddTraits(.isToggle)
    }
}
