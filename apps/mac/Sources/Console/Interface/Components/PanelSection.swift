import ConsoleKit
import SwiftUI

/// Every section of a page: its label, then what's in it. With `sections`, it can be dragged to another place.
struct PanelSection<Content: View>: View {
    let title: String
    let icon: Icon
    var sections: Sections?
    @ViewBuilder var content: Content

    var body: some View {
        // A label sits closer to its own cards (compact) than to the section above (Space.section).
        VStack(alignment: .leading, spacing: Theme.Space.compact) {
            SectionHeading(title: title, icon: icon, sections: sections)
            VStack(alignment: .leading, spacing: Theme.Space.gap) { content }
        }
    }
}
