import ConsoleKit
import SwiftUI

/// What a row offers: a badge-shaped capsule, filled white so it reads as a button. A second one beside it is quiet, so
/// one of them leads. With an icon it shows that instead, and its title is for VoiceOver.
struct ActionButton: View {
    let title: String
    var icon: Icon?
    var isQuiet = false
    let action: () -> Void
    @Environment(\.look) private var look

    var body: some View {
        Button(action: action) {
            let label = Group {
                if let icon {
                    icon.square(Theme.Size.mark).square(Theme.Size.chip)
                } else {
                    Text(title).font(Theme.Typeface.label).textTransition(title).padding(
                        .horizontal, Theme.Space.compact)
                }
            }
            .frame(height: Theme.Size.chip)
            .contentShape(look.chip)
            if isQuiet {
                label.foregroundStyle(.primary).glass(look.glassOn, in: look.chip)
            } else {
                label.foregroundStyle(Theme.Palette.onText).background(look.chip.fill(Theme.Palette.on))
            }
        }
        .buttonStyle(Press())
        .accessibilityLabel(title)
    }
}
