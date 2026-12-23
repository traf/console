import SwiftUI

/// The one action a row offers: a badge-shaped capsule, filled white so it reads as a button.
struct ActionButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(Theme.Typeface.label).foregroundStyle(Theme.Palette.onText).textTransition(title)
                .padding(.horizontal, Theme.Space.compact)
                .frame(height: Theme.Size.chip)
                .background(Capsule().fill(Theme.Palette.on))
        }
        .buttonStyle(Press())
    }
}
