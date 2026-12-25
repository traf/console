import SwiftUI

/// The theme's line between things: a hairline in Glass, dots in Dot, and only its space in Mono.
struct SeparatorLine: View {
    @Environment(\.look) private var look

    var body: some View {
        Group {
            switch look {
            case .glass: Rectangle().fill(Theme.Palette.line)
            case .mono: Color.clear
            case .dot: Line().stroke(Theme.Dot.off, style: Theme.Dot.line)
            }
        }
        .frame(height: Theme.Size.line)
    }
}

private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}
