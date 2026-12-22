import ConsoleKit
import SwiftUI

/// The logo and page title, an "Update available" badge when there is one, and the one button that opens
/// settings, or goes back home. On every page but home, the logo turns into a back arrow.
struct Header: View {
    let title: String
    let isHome: Bool
    /// Goes back home, on every page but home; nil on home, where the logo shows.
    var back: (() -> Void)?
    let updater: Updater
    let action: () -> Void

    var body: some View {
        HStack(spacing: Theme.Space.compact) {
            ZStack {
                if let back {
                    Button(action: back) {
                        Icon.arrowLeft.frame(width: Theme.Size.icon, height: Theme.Size.icon)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(Press())
                    .accessibilityLabel("Back")
                    .transition(.opacity)
                } else {
                    Icon.logo.frame(width: Theme.Size.icon, height: Theme.Size.icon).transition(.opacity)
                }
            }
            Text(title).font(Theme.Typeface.title).textTransition(title)
            Spacer()
            HStack(spacing: Theme.Space.cluster) {
                if updater.state != .current {
                    UpdateBadge(updater: updater).transition(.opacity)
                }
                // Settings opens and closes from the same spot, so the pointer never has to move.
                IconButton(
                    icon: isHome ? .settingsSliderHor : .crossMedium,
                    label: isHome ? "Settings" : "Close \(title)", action: action)
            }
        }
        .frame(height: Theme.Size.control)
        .animation(Theme.Motion.page, value: title)
        .animation(Theme.Motion.page, value: back == nil)
        .animation(Theme.Motion.page, value: updater.state)
    }
}

/// "Update available", in the same glass as the settings button. Clicking it rolls the label to "Updating" in
/// the same space, with a sheen passing over it like the one on a card turning on, until Console restarts.
private struct UpdateBadge: View {
    let updater: Updater

    private var updating: Bool { updater.state == .updating }

    var body: some View {
        Button {
            updater.update()
        } label: {
            // The longer label holds the width.
            Text("Update available").hidden().overlay {
                Text(updating ? "Updating" : "Update available").fixedSize().textTransition(updating)
            }
            .font(Theme.Typeface.label)
            .foregroundStyle(.primary)
            .padding(.horizontal, Theme.Space.inset)
            .frame(height: Theme.Size.control)
            .contentShape(Capsule())
        }
        .buttonStyle(Press())
        .disabled(updating)
        .glassEffect(.regular.interactive(), in: Capsule())
        .overlay { if updating { Shimmer().clipShape(Capsule()) } }
        .accessibilityLabel(updating ? "Updating" : "Update available")
        .accessibilityHint(updating ? "" : "Installs the update and restarts Console")
    }
}
