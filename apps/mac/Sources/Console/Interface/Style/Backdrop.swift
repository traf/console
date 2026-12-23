import AppKit
import SwiftUI

/// The blurred desktop behind a panel, the same material macOS uses under its own menu bar windows. The
/// panel's glass sits on top, translucent, so the wallpaper comes through.
struct Backdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = Theme.Palette.blur
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
