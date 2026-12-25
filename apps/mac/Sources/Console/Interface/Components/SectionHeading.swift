import ConsoleKit
import SwiftUI

/// A section's label: a small icon and the name in Geist Mono capitals, then a line, and the handle to drag
/// it by where sections can be reordered. Only Glass has the icon.
struct SectionHeading: View {
    let title: String
    let icon: Icon
    var sections: Sections?
    @Environment(\.look) private var look

    var body: some View {
        HStack(spacing: Theme.Space.compact) {
            HStack(spacing: Theme.Space.tight) {
                if look == .glass { icon.square(Theme.Size.labelIcon) }
                Text(title.uppercased()).font(Theme.Typeface.label).tracking(Theme.Typeface.labelTracking)
            }
            .foregroundStyle(.tertiary)
            SeparatorLine()
            if let sections { DragHandle(name: title, sections: sections) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isHeader)
        .accessibilityActions {
            if let sections, sections.canMove(title, by: -1) { Button("Move up") { sections.move(title, by: -1) } }
            if let sections, sections.canMove(title, by: 1) { Button("Move down") { sections.move(title, by: 1) } }
        }
    }
}
