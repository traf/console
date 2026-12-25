import SwiftUI

/// The name of a card, row or reading: Geist, or Geist Mono capitals in Mono.
struct Name: View {
    let text: String
    @Environment(\.look) private var look

    init(_ text: String) { self.text = text }

    var body: some View {
        switch look {
        case .glass, .dot: Text(text).font(Theme.Typeface.title).textTransition(text)
        case .mono:
            Text(text).font(Theme.Typeface.label).tracking(Theme.Mono.tracking).textCase(.uppercase)
                .textTransition(text)
        }
    }
}
