import SwiftUI

/// A keyboard shortcut shown as a small badge. A short one is as wide as a row's switch, so trailing controls line up.
struct Shortcut: View {
    let keys: String
    /// Sunken when it can be changed.
    let isField: Bool
    @Environment(\.look) private var look

    init(_ keys: String, isField: Bool = false) {
        self.keys = keys
        self.isField = isField
    }

    var body: some View {
        Badge(
            width: keys.count > 2 ? nil : look == .glass ? Theme.Size.switchWidth : Theme.Flat.shortcut,
            glass: isField ? look.well : look.glass
        ) { Text(keys).font(Theme.Typeface.key) }
        .accessibilityLabel(
            "Shortcut \(keys)")
    }
}
