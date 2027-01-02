import SwiftUI

/// The panel's sections as rows in settings: a switch to show each one, and the panel's own handle to move it. Moving one
/// here moves it on the panel.
struct SectionRows: View {
    let sections: Sections
    @Environment(\.look) private var look
    @Environment(\.page) private var page

    var body: some View {
        // Always declared in the same order, so moving one never rebuilds it.
        let names = sections.names, fixed = names.sorted()
        SectionStack(
            places: fixed.map { names.firstIndex(of: $0) ?? 0 },
            lifted: sections.lifted.flatMap { lifted in fixed.firstIndex(of: lifted.name).map { ($0, lifted.top) } },
            gap: sections.gap, isBounded: true
        ) {
            ForEach(fixed, id: \.self) { name in
                let isLifted = sections.lifted?.name == name
                if let card = sections.order.card(name) {
                    SwitchRow(card: card, sections: sections)
                        .background { look.card.fill(Theme.Palette.lifted).opacity(isLifted ? 1 : 0) }
                        .overlay(alignment: .top) {
                            RowSeparator(icons: false).offset(y: -sections.gap)
                                .opacity(isLifted || name == names.first ? 0 : 1)
                        }
                        .opacity(sections.lifted == nil || isLifted ? 1 : Theme.Palette.behind)
                        // A row that makes way moves whole, or its handle trails behind.
                        .geometryGroup()
                        .zIndex(sections.top == name ? 1 : 0)
                        .onGeometryChange(for: CGFloat.self) {
                            $0.size.height
                        } action: {
                            sections.measure(name, height: $0)
                        }
                }
            }
        }
        .sensoryFeedback(.alignment, trigger: names) { _, _ in page?.isShowing == true }
        // The panel can close with the button still down.
        .onDisappear { sections.drop() }
    }
}
