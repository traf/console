import AppKit
import SwiftUI

/// How every icon inside is drawn.
public enum IconStyle: Sendable {
    case round
    /// Without any rounding.
    case square
    /// In dots, where it's large enough to still read.
    case dotted
}

extension EnvironmentValues {
    @Entry public var iconStyle = IconStyle.round
}

/// One-color artwork, tinted by the surrounding foreground style.
struct TemplateImage: View {
    let image: NSImage
    @Environment(\.iconStyle) private var style
    @Environment(\.redactionReasons) private var redaction

    var body: some View {
        // macOS blanks out a picture that is still loading, but not dots.
        if style == .dotted, redaction.isEmpty {
            GeometryReader { place in
                let side = min(place.size.width, place.size.height)
                if side >= DottedImage.smallest {
                    DottedImage(image: image, side: side)
                } else {
                    picture
                }
            }
        } else {
            picture
        }
    }

    private var picture: some View {
        Image(nsImage: image).renderingMode(.template).resizable().aspectRatio(contentMode: .fit)
    }
}
