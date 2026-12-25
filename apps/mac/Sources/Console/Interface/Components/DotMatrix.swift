import SwiftUI

/// A grid of dots, or the columns of it that are lit. Those move a column at a time.
struct DotMatrix: Shape {
    let columns: Int
    let rows: Int
    var lit: ClosedRange<CGFloat>?
    /// Leaves out the dot in each corner, of the grid and of what's lit.
    var isRounded = false
    /// The dots that aren't lit instead.
    var isRest = false

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(lit?.lowerBound ?? 0, lit?.upperBound ?? CGFloat(columns)) }
        set { if lit != nil { lit = min(newValue.first, newValue.second)...max(newValue.first, newValue.second) } }
    }

    private func has(_ column: Int, _ row: Int, in columns: [Int]) -> Bool {
        guard columns.contains(column) else { return false }
        let isCorner = (column == columns.first || column == columns.last) && (row == 0 || row == rows - 1)
        return !(isRounded && isCorner)
    }

    func path(in rect: CGRect) -> Path {
        let place = min(rect.width / CGFloat(columns), rect.height / CGFloat(rows))
        let radius = place * Theme.Dot.radius
        let all = Array(0..<columns)
        let on = all.filter { lit?.contains(CGFloat($0) + 0.5) ?? true }
        return Path { path in
            for column in all {
                for row in 0..<rows where has(column, row, in: all) && has(column, row, in: on) != isRest {
                    let center = CGPoint(
                        x: rect.midX + (CGFloat(column) + 0.5 - CGFloat(columns) / 2) * place,
                        y: rect.midY + (CGFloat(row) + 0.5 - CGFloat(rows) / 2) * place)
                    path.addEllipse(
                        in: CGRect(x: center.x, y: center.y, width: 0, height: 0).insetBy(dx: -radius, dy: -radius))
                }
            }
        }
    }
}
