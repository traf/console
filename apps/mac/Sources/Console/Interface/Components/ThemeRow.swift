import SwiftUI

/// Picks light or dark, or leaves it to macOS.
struct ThemeRow: View {
    @AppStorage(Appearance.key) private var choice = Appearance.system

    var body: some View {
        DropdownRow(title: "Theme", choice: $choice) { $0.icon.square(Theme.Size.mark) }
    }
}
