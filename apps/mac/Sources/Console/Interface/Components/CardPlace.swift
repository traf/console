import ConsoleKit
import SwiftUI

/// Tells a card's live video where the card is, so the video can grow out of it.
struct CardPlace: NSViewRepresentable {
    let video: Video

    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ view: NSView, context: Context) { video.card = view }
}
