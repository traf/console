import ConsoleKit
import SwiftUI

/// A section's label: a small icon and the name in Geist Mono capitals, then a line, and the handle to drag
/// it by where sections can be reordered. Before that goes the code for a phone, where one can be linked. Only Glass has the icon.
struct SectionHeading: View {
    let title: String
    let icon: Icon
    var sections: Sections?
    var phone: Phone?
    @Environment(\.look) private var look

    var body: some View {
        HStack(spacing: Theme.Space.compact) {
            HStack(spacing: Theme.Space.tight) {
                if look == .glass { icon.square(Theme.Size.labelIcon) }
                Text(title.uppercased()).font(Theme.Typeface.label).tracking(Theme.Typeface.labelTracking)
            }
            .foregroundStyle(.tertiary)
            SeparatorLine()
            if let phone { PhoneButton(phone: phone) }
            if let sections { DragHandle(name: title, sections: sections) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isHeader)
        .accessibilityActions { if let phone { Button(PhoneButton.purpose, action: phone.showCode) } }
        .moveActions(title, in: sections)
    }
}
