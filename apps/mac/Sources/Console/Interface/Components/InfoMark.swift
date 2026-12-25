import ConsoleKit
import SwiftUI

/// A small info icon, or a badge such as "+5", that explains on hover what a row can't: a native popover,
/// quicker and easier to read than a tooltip. The first paragraph says what it is; the rest is quieter.
struct InfoMark: View {
    let text: String
    var label: String?
    @State private var isShown = false
    @Environment(\.look) private var look

    var body: some View {
        mark
            .hoverPopover(isShown: $isShown) { InfoText(text: text) }
            .animation(Theme.Motion.hover, value: isShown)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var mark: some View {
        if let label {
            Badge(glass: isShown ? look.glassOn : look.glass) {
                Text(label).font(Theme.Typeface.label).foregroundStyle(isShown ? .primary : .secondary)
            }
        } else {
            Icon.circleInfo.square(Theme.Size.mark).foregroundStyle(isShown ? .secondary : .tertiary)
        }
    }
}

private struct InfoText: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.compact) {
            ForEach(Array(text.components(separatedBy: "\n\n").enumerated()), id: \.offset) { index, paragraph in
                Text(paragraph).foregroundStyle(index == 0 ? .primary : .secondary)
            }
        }
        .font(Theme.Typeface.detail)
        // Rows hold their text to one line, which would carry over.
        .lineLimit(nil)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: Theme.Size.info, alignment: .leading)
        .padding(Theme.Space.inset)
    }
}
