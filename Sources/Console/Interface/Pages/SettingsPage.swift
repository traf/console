import AppKit
import ConsoleKit
import SwiftUI

/// App-wide options, the version (which opens its release notes) and Quit, in one list of rows without icons, like a
/// native preferences list. Who made it sits underneath.
struct SettingsPage: View {
    let login: Login
    let updater: Updater

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.gap) {
            RowCard {
                SwitchRow(card: login.card)
                RowSeparator(icons: false)
                SwitchRow(card: updater.card)
                RowSeparator(icons: false)
                LinkRow(title: "Console v\(updater.version)", url: updater.changes)
                RowSeparator(icons: false)
                QuitRow()
            }
            ForEach(login.notices) { NoticeRow(notice: $0) }
            if Updater.needsMove { NoticeRow(notice: Notice("Move Console to Applications to get updates")) }
            Credit().padding(.top, Theme.Space.gap)
        }
    }
}

/// A card's switch as a row: its title, and the switch trailing. The whole row toggles.
private struct SwitchRow: View {
    let card: Card
    @State private var hovering = false

    var body: some View {
        Button(action: card.toggle) {
            Row(title: card.title, hovering: hovering) { CardSwitch(card: card) }
        }
        .buttonStyle(Press(.row))
        .disabled(card.isBusy)
        .onHover { hovering = $0 }
        .animation(Theme.Motion.hover, value: hovering)
        .accessibilityLabel(card.title)
        .accessibilityValue(card.isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
    }
}

/// Quit as a row, with its shortcut where a switch would be.
private struct QuitRow: View {
    @State private var hovering = false

    var body: some View {
        Button {
            NSApp.terminate(nil)
        } label: {
            Row(title: "Quit Console", hovering: hovering) { Shortcut("⌘Q") }
        }
        .buttonStyle(Press(.row))
        .keyboardShortcut("q")
        .onHover { hovering = $0 }
        .animation(Theme.Motion.hover, value: hovering)
    }
}

/// Who made Console, as a quiet line of text. Only the name is a link, and it dims a little on hover.
private struct Credit: View {
    private static let maker = URL(string: "https://visual.systems")!
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("A ").foregroundStyle(.secondary)
            Button {
                NSWorkspace.shared.open(Self.maker)
            } label: {
                Text("VisualSystem™")
                    .opacity(hovering ? Theme.Palette.linkHover : 1)
                    .contentShape(Rectangle().inset(by: -Theme.Space.tight))
            }
            .buttonStyle(Press())
            .onHover { hovering = $0 }
            .animation(Theme.Motion.hover, value: hovering)
            .accessibilityAddTraits(.isLink)
            .accessibilityHint(Self.maker.host() ?? "")
            Text(" product").foregroundStyle(.secondary)
        }
        .font(Theme.Typeface.detail)
        .frame(maxWidth: .infinity)
    }
}
