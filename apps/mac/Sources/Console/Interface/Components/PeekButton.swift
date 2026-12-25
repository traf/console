import ConsoleKit
import SwiftUI

/// Shows a row's page beside the panel, and puts it away again.
struct PeekButton: View {
    let entry: Ranking.Entry
    @Binding var isShown: Bool

    var body: some View {
        ActionButton(title: isShown ? "Hide" : "Peek", isQuiet: true) { isShown.toggle() }
            .background(
                NativePopover(isShown: isShown, close: { isShown = false }) {
                    PeekView(entry: entry) { isShown = false }
                })
    }
}
