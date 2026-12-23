import ConsoleKit
import SwiftUI

/// A section's label: a small icon and the name in Geist Mono capitals, then a hairline, and the handle to drag
/// it by where sections can be reordered.
struct SectionHeading: View {
    let title: String
    let icon: Icon
    var sections: Sections?

    var body: some View {
        HStack(spacing: Theme.Space.compact) {
            HStack(spacing: Theme.Space.tight) {
                icon.square(Theme.Size.labelIcon)
                Text(title.uppercased()).font(Theme.Typeface.label).tracking(Theme.Typeface.labelTracking)
            }
            .foregroundStyle(.tertiary)
            Rectangle().fill(Theme.Palette.line).frame(height: Theme.Size.line)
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
