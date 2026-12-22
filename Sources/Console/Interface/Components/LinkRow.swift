import AppKit
import ConsoleKit
import SwiftUI

/// A row that opens a web page: its title (and icon, if any), and an arrow where a switch would be. The whole row is the
/// link, tinting on hover like any row.
struct LinkRow: View {
    var glyph: Glyph?
    let title: String
    var emphasis: String?
    let url: URL
    @State private var hovering = false

    var body: some View {
        Button {
            NSWorkspace.shared.open(url)
        } label: {
            Row(glyph: glyph, title: title, emphasis: emphasis, hovering: hovering) {
                Icon.arrowUpRight.frame(width: Theme.Size.glyph, height: Theme.Size.glyph)
                    .foregroundStyle(hovering ? .secondary : .tertiary)
            }
        }
        .buttonStyle(Press(.row))
        .onHover { hovering = $0 }
        .animation(Theme.Motion.hover, value: hovering)
        .accessibilityAddTraits(.isLink)
        .accessibilityHint(url.host() ?? "")
    }
}
