import ConsoleKit
import SwiftUI

/// A card's switch as a row: its title, and the switch trailing. The whole row toggles. With `sections`, it's that
/// section's, and can be dragged to another place.
struct SwitchRow: View {
    let card: Card
    var sections: Sections?

    var body: some View {
        RowButton(title: card.title, action: card.toggle) { _ in CardSwitch(card: card) }
            .disabled(card.isBusy)
            .accessibilityLabel(card.title)
            .accessibilityValue(card.isOn ? "On" : "Off")
            .accessibilityAddTraits(.isToggle)
            .moveActions(card.title, in: sections)
            // On top, since a press on anything inside the row would toggle it too.
            .overlay(alignment: .trailing) {
                if let sections {
                    DragHandle(name: card.title, sections: sections)
                        .padding(.trailing, Theme.Space.inset + Theme.Size.switchWidth + Theme.Space.inset)
                        .accessibilityHidden(true)
                }
            }
    }
}
