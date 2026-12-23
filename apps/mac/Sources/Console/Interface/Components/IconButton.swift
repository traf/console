import ConsoleKit
import SwiftUI

/// A round icon-only button in glass.
struct IconButton: View {
    let icon: Icon
    let label: String
    let action: () -> Void

    var body: some View {
        GlassButton(label: label, action: action) { icon.square(Theme.Size.glyph).square(Theme.Size.control) }
    }
}

/// A button in native Liquid Glass. It floats over the pages as they scroll under the header, or over live video, so it
/// blurs what passes beneath it and answers hover and press the way the system's own glass buttons do.
struct GlassButton<Content: View>: View {
    let label: String
    let action: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        Button(action: action) {
            content.foregroundStyle(.primary).contentShape(Capsule())
        }
        .buttonStyle(Press())
        .glassEffect(.regular.interactive(), in: Capsule())
        .accessibilityLabel(label)
    }
}
