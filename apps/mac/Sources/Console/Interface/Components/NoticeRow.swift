import ConsoleKit
import SwiftUI

/// A status or problem line under a section, with its fix as a small button.
struct NoticeRow: View {
    let notice: Notice
    @Environment(\.look) private var look

    var body: some View {
        HStack(spacing: Theme.Space.compact) {
            Icon.exclamationTriangle.square(Theme.Size.mark).foregroundStyle(.secondary)
            Text(notice.text).font(Theme.Typeface.detail).foregroundStyle(.secondary).textTransition(notice.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let fix = notice.fix {
                ActionButton(title: fix.title, action: fix.perform)
            }
        }
        .padding(.vertical, Theme.Space.compact)
        .padding(.horizontal, look == .glass ? Theme.Space.compact : Theme.Space.inset)
        .glass(look.glass, in: look.card)
    }
}
