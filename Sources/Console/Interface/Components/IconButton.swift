import ConsoleKit
import SwiftUI

/// A round icon-only button in native Liquid Glass. It floats over the pages as they scroll under the header,
/// so it blurs what passes beneath it and answers hover and press the way the system's own glass buttons do.
struct IconButton: View {
    let icon: Icon
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            icon.frame(width: Theme.Size.glyph, height: Theme.Size.glyph)
                .foregroundStyle(.primary)
                .frame(width: Theme.Size.control, height: Theme.Size.control)
                .contentShape(Capsule())
        }
        .buttonStyle(Press())
        .glassEffect(.regular.interactive(), in: Capsule())
        .accessibilityLabel(label)
    }
}
