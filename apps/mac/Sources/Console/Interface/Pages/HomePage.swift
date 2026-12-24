import ConsoleKit
import SwiftUI

/// Every utility's sections, in the user's order. One being dragged lifts off the page, and the rest dim behind it.
struct HomePage: View {
    let utilities: [any Utility]
    let sections: Sections

    var body: some View {
        SectionStack(places: utilities.map { sections.names.firstIndex(of: $0.name) ?? 0 }, lifted: lifted) {
            ForEach(utilities.indices, id: \.self) { index in
                let utility = utilities[index], isLifted = sections.lifted?.name == utility.name
                UtilitySection(utility: utility, sections: sections)
                    .background {
                        Theme.Shape.inset.fill(Theme.Palette.lifted).padding(-Theme.Space.compact)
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
        // A row folding away takes its card and the sections below along, in step with the panel.
        .animation(
            Theme.Motion.page, value: utilities.flatMap(\.rankings).filter(\.isWhole).map { $0.entries.map(\.id) }
        )
        .dropdowns()
        .sensoryFeedback(.alignment, trigger: sections.names)
        // The panel can close with the button still down.
        .onDisappear { sections.drop() }
    }

    private var lifted: (index: Int, top: CGFloat)? {
        guard let lifted = sections.lifted, let index = utilities.firstIndex(where: { $0.name == lifted.name })
        else { return nil }
        return (index, lifted.top)
    }
}
