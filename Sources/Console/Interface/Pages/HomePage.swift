import ConsoleKit
import SwiftUI

/// Every utility's sections, in panel order.
struct HomePage: View {
    let utilities: [any Utility]

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.section) {
            ForEach(utilities.indices, id: \.self) { index in
                let utility = utilities[index]
                PanelSection(
                    title: utility.name, icon: utility.icon, meters: utility.meters, cards: utility.cards,
                    rankings: utility.rankings,
                    notices: utility.notices)
            }
        }
    }
}
