import AppKit
import ConsoleKit
import SwiftUI

/// What's beside the panel: the row it belongs to, with what can be done about it, over its page in a frame.
struct PeekView: View {
    static let browser = "Open in browser"
    let entry: Ranking.Entry
    let close: () -> Void

    var body: some View {
        if let page = entry.page {
            VStack(spacing: 0) {
                Row(glyph: entry.glyph, title: entry.title, detail: detail(page), isBare: true) {
                    HStack(spacing: Theme.Space.cluster) {
                        if let action = entry.action { AskingButton(action: action, willPerform: close) }
                        ActionButton(title: Self.browser, isQuiet: true) { NSWorkspace.shared.open(page) }
                        ActionButton(title: "Close", icon: .crossMedium, isQuiet: true, action: close)
                    }
                    .fixedSize()
                }
                PeekPage(url: page).clipShape(Theme.Shape.page).padding([.horizontal, .bottom], Theme.Space.gap)
            }
            .fixedSize()
            .background(PeekSurface())
            .pickedLook()
        }
    }

    private func detail(_ page: URL) -> String {
        [page.port.map { "Port \($0)" }, entry.detail].compactMap(\.self).joined(separator: " · ")
    }
}

/// A card's surface on the panel's, out to the popover's edges and its arrow, so a dark page still stands out from it.
private struct PeekSurface: View {
    @Environment(\.look) private var look

    var body: some View {
        Rectangle().fill(look.panel.fill).overlay(look.glass.fill).ignoresSafeArea()
    }
}
