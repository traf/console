import AppKit
import ConsoleKit
import SwiftUI

/// App-wide options and Quit, then About: the version, and room for links. Settings is all rows without icons,
/// like a native preferences list.
struct SettingsPage: View {
    let login: Login
    let updater: Updater
    private static let maker = URL(string: "https://visual.systems/console")!

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.section) {
            VStack(alignment: .leading, spacing: Theme.Space.compact) {
                SectionHeading(title: "General", icon: .toggle)
                VStack(alignment: .leading, spacing: Theme.Space.gap) {
                    RowCard {
                        SwitchRow(card: login.card)
                        RowSeparator(icons: false)
                        QuitRow()
                    }
                    ForEach(login.notices) { NoticeRow(notice: $0) }
                    if Updater.needsMove { NoticeRow(notice: Notice("Move Console to Applications to get updates")) }
                }
            }
            VStack(alignment: .leading, spacing: Theme.Space.compact) {
                SectionHeading(title: "About", icon: .circleInfo)
                RowCard {
                    Row(title: "Version") {
                        Text(updater.version).font(Theme.Typeface.value).foregroundStyle(.secondary)
                    }
                    RowSeparator(icons: false)
                    LinkRow(title: "What’s new", url: updater.changes)
                    RowSeparator(icons: false)
                    LinkRow(title: "A VisualSystem™ product", emphasis: "VisualSystem™", url: Self.maker)
                }
            }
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
