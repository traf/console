import AppKit
import SwiftUI

/// What a card or row shows as its icon: one of Console's icons, a symbol borrowed from macOS so a utility can
/// match the system UI it controls (tinted like the icons), or an app's own full-color icon.
public enum Glyph: View {
    case icon(Icon)
    case image(NSImage)
    case app(NSImage)

    public var body: some View {
        switch self {
        case .icon(let icon): icon
        case .image(let image):
            Image(nsImage: image).renderingMode(.template).resizable().aspectRatio(contentMode: .fit)
        case .app(let image): Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
        }
    }
}
