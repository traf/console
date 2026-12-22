import SwiftUI

/// A keyboard shortcut shown as a small badge, as wide as a row's switch so trailing controls line up.
struct Shortcut: View {
    let keys: String
    init(_ keys: String) { self.keys = keys }

    var body: some View {
        Badge(width: Theme.Size.switchWidth) { Text(keys).font(Theme.Typeface.key) }.accessibilityLabel(
            "Shortcut \(keys)")
    }
}
