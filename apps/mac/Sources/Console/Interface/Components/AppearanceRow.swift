import SwiftUI

/// Picks light or dark, or leaves it to macOS.
struct AppearanceRow: View {
    @AppStorage(Appearance.key) private var choice = Appearance.system

    var body: some View {
        DropdownRow(title: "Appearance", choice: $choice) { $0.icon.square(Theme.Size.mark) }
    }
}
