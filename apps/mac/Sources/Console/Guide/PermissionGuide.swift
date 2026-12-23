import ConsoleKit
import SwiftUI

/// The guide's card: what to do, with a beak pointing at where to do it.
struct PermissionGuide: View {
    let guide: Guide
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.inset) {
            HStack(alignment: .top, spacing: Theme.Space.compact) {
                VStack(alignment: .leading, spacing: Theme.Space.tight) {
                    Text(title).font(Theme.Typeface.step).textTransition(title)
                    Text(detail).font(Theme.Typeface.detail).foregroundStyle(.secondary).textTransition(detail)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                IconButton(icon: .crossMedium, label: "Close", action: close)
            }
            if !guide.isAway, guide.beak == nil, !guide.isMarked { SwitchExample() }
            HStack {
                Spacer()
                ActionButton(title: "Start over") { guide.start() }
            }
        }
        .padding(.top, Theme.Size.beak)
        .panelFrame(in: Callout(tip: guide.beak))
        .animation(Theme.Motion.page, value: guide.beak)
        // The window animates to a new height; the card stays at its top meanwhile.
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var title: String { guide.isAway ? "Open System Settings" : "Turn on Console" }

    private var detail: String {
        if guide.isAway { return "Start over takes you back to it" }
        // Without a beak the card is beside the window, not under the ring.
        if guide.isMarked { return guide.beak == nil ? "Marked in the window" : "Marked right above" }
        return guide.beak == nil
            ? "Find this row under \(guide.permission?.name ?? "")" : "Confirm in the window that opened"
    }
}
