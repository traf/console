import SwiftUI

/// Sections under each other in their own order, whatever order they're declared in, so moving one never rebuilds it.
/// The one being dragged goes where the pointer has it, and leaves its gap open.
struct SectionStack: Layout {
    /// The place of each subview from the top.
    let places: [Int]
    /// The subview being dragged, and its top.
    var lifted: (index: Int, top: CGFloat)?
    var gap = Theme.Space.section
    /// The one being dragged stops at the ends, for a stack on a card.
    var isBounded = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? Theme.Size.panel - 2 * Theme.Space.edge
        let slots = Sections.slots(subviews.map { height($0, width) }, gap: gap)
        return CGSize(width: width, height: max(slots.last! - gap, 0))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let order = subviews.indices.sorted { places[$0] < places[$1] }
        let slots = Sections.slots(order.map { height(subviews[$0], bounds.width) }, gap: gap)
        for (index, slot) in zip(order, slots) {
            var y = slot
            if let lifted, lifted.index == index {
                let end = bounds.height - height(subviews[index], bounds.width)
                y = isBounded ? min(max(lifted.top, 0), end) : lifted.top
            }
            subviews[index].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + y),
                proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }

    private func height(_ subview: LayoutSubview, _ width: CGFloat) -> CGFloat {
        subview.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
    }
}
