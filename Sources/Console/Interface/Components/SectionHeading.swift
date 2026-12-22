import ConsoleKit
import SwiftUI

/// A section's label: a small icon and the name in Geist Mono capitals, followed by a hairline to the edge.
struct SectionHeading: View {
    let title: String
    let icon: Icon

    var body: some View {
        HStack(spacing: Theme.Space.compact) {
            HStack(spacing: Theme.Space.tight) {
                icon.frame(width: Theme.Size.labelIcon, height: Theme.Size.labelIcon)
                Text(title.uppercased()).font(Theme.Typeface.label).tracking(Theme.Typeface.labelTracking)
            }
            .foregroundStyle(.tertiary)
            Rectangle().fill(Theme.Palette.line).frame(height: Theme.Size.line)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isHeader)
    }
}
