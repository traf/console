import ConsoleKit
import SwiftUI

/// The utilities' sections, in the user's order and without the ones hidden in settings. One being dragged lifts off the
/// page, and the rest dim behind it.
struct HomePage: View {
    let utilities: [any Utility]
    let sections: Sections
    let phone: Phone
    let openSettings: () -> Void
    @Environment(\.look) private var look
    @Environment(\.page) private var page

    var body: some View {
        Group {
            if shown.isEmpty { nothing } else { stack }
        }
        // A hidden section reads nothing.
        .onChange(of: sections.order.awake) { before, now in
            for utility in utilities where before.contains(utility.name) != now.contains(utility.name) {
                if now.contains(utility.name) { utility.panelDidOpen() } else { utility.panelDidClose() }
            }
        }
        .dropdowns()
        // Only for what's in sight: settings changes them too.
        .sensoryFeedback(.alignment, trigger: sections.names) { _, _ in page?.isShowing == true }
        // The panel can close with the button still down.
        .onDisappear { sections.drop() }
    }

    private var stack: some View {
        SectionStack(
            places: shown.map { sections.names.firstIndex(of: utilities[$0].name) ?? 0 }, lifted: lifted
        ) {
            ForEach(shown, id: \.self) { index in
                let utility = utilities[index], isLifted = sections.lifted?.name == utility.name
                UtilitySection(
                    utility: utility, sections: sections, phone: utility.name == phone.section ? phone : nil
                )
                .background {
                    look.card.fill(Theme.Palette.lifted).padding(-Theme.Space.compact)
                        .opacity(isLifted ? 1 : 0)
                }
                .opacity(sections.lifted == nil || isLifted ? 1 : Theme.Palette.behind)
                .zIndex(sections.top == utility.name ? 1 : 0)
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: {
                    sections.measure(utility.name, height: $0)
                }
            }
        }
    }

    /// The places in `utilities` of the ones that show. A utility keeps its number, so hiding one never rebuilds another.
    private var shown: [Int] { utilities.indices.filter { sections.names.contains(utilities[$0].name) } }

    private var nothing: some View {
        RowCard {
            Row(title: "All sections are hidden") { ActionButton(title: "Settings", action: openSettings) }
        }
    }

    private var lifted: (index: Int, top: CGFloat)? {
        guard let lifted = sections.lifted, let index = shown.firstIndex(where: { utilities[$0].name == lifted.name })
        else { return nil }
        return (index, lifted.top)
    }
}
