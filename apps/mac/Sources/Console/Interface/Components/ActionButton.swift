import SwiftUI

/// What a row offers: a badge-shaped capsule, filled white so it reads as a button. A second one beside it is quiet, so
/// one of them leads.
struct ActionButton: View {
    let title: String
    var isQuiet = false
    /// As tall as the header's buttons, to sit beside one.
    var isLarge = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            let label = Text(title).font(Theme.Typeface.label).textTransition(title)
                .padding(.horizontal, isLarge ? Theme.Space.inset : Theme.Space.compact)
                .frame(height: isLarge ? Theme.Size.control : Theme.Size.chip)
                .contentShape(Capsule())
            if isQuiet {
                label.foregroundStyle(.primary).glass(Theme.Palette.glassOn, in: Capsule())
            } else {
                label.foregroundStyle(Theme.Palette.onText).background(Capsule().fill(Theme.Palette.on))
            }
        }
        .buttonStyle(Press())
    }
}
