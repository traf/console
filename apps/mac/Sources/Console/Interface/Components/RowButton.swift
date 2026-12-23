import SwiftUI

/// A row that does something when clicked, anywhere on it. It tints under the pointer, and tells its control, so that
/// can answer too. Every clickable row is one.
struct RowButton<Control: View>: View {
    let title: String
    let action: () -> Void
    @ViewBuilder let control: (_ hovering: Bool) -> Control
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Row(title: title, hovering: hovering) { control(hovering) }
        }
        .buttonStyle(Press(.row))
        .onHover { hovering = $0 }
        .animation(Theme.Motion.hover, value: hovering)
    }
}
