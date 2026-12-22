import SwiftUI

/// The panel's shape with a beak on its top edge, pointing at `tip` (from the leading edge). Without a tip the
/// beak's room stays empty, so the card keeps its size as the beak comes and goes.
struct Callout: InsettableShape {
    var tip: CGFloat?
    private var inset: CGFloat = 0

    init(tip: CGFloat?) { self.tip = tip }

    var animatableData: CGFloat {
        get { tip ?? 0 }
        set { if tip != nil { tip = newValue } }
    }

    func inset(by amount: CGFloat) -> Callout {
        var copy = self
        copy.inset += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let height = Theme.Size.beak
        let body = CGRect(x: rect.minX, y: rect.minY + height, width: rect.width, height: rect.height - height)
            .insetBy(dx: inset, dy: inset)
        let card = Path(roundedRect: body, cornerRadius: Theme.Radius.panel - inset)
        guard let tip else { return card }
        let x = rect.minX + tip
        // As wide as it is tall on each side, with the point just rounded off.
        var beak = Path()
        beak.move(to: CGPoint(x: x - height, y: body.minY + 1))
        beak.addLine(to: CGPoint(x: x - 2, y: body.minY - height + 2 + inset))
        beak.addQuadCurve(
            to: CGPoint(x: x + 2, y: body.minY - height + 2 + inset),
            control: CGPoint(x: x, y: body.minY - height + inset))
        beak.addLine(to: CGPoint(x: x + height, y: body.minY + 1))
        beak.closeSubpath()
        return card.union(beak)
    }
}
