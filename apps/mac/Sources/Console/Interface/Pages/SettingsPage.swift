import AppKit
import ConsoleKit
import SwiftUI

/// App-wide options in sections, each a list of rows without icons, like a native preferences list. The version
/// and who made it sit underneath.
struct SettingsPage: View {
    let login: Login
    let updater: Updater
    let hotkey: Hotkey
    let sections: Sections

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.section) {
            PanelSection(title: "General", icon: .settingsSliderHor) {
                RowCard {
                    SwitchRow(card: login.card)
                    RowSeparator(icons: false)
                    SwitchRow(card: updater.card)
                }
                ForEach(login.notices) { NoticeRow(notice: $0) }
                if Updater.needsMove { NoticeRow(notice: Notice("Move Console to Applications to get updates")) }
            }
            PanelSection(title: "Theming", icon: .colorPalette) {
                RowCard {
                    ThemeRow()
                    RowSeparator(icons: false)
                    AppearanceRow()
                    RowSeparator(icons: false)
                    ToggleColorRow()
                }
            }
            PanelSection(title: "Sections", icon: .layoutTop) {
                RowCard { SectionRows(sections: sections) }
            }
            PanelSection(title: "Console", icon: .logo) {
                RowCard {
                    ShortcutRow(title: "Keyboard shortcut", hotkey: hotkey)
                    RowSeparator(icons: false)
                    RowButton(title: "Quit Console") {
                        NSApp.terminate(nil)
                    } control: { _ in
                        Shortcut("⌘Q")
                    }
                    .keyboardShortcut("q")
                }
            }
            Credit(updater: updater)
        }
        .dropdowns()
    }
}

/// The version, which opens its release notes, and who made it, as a quiet line of text.
private struct Credit: View {
    private static let maker = URL(string: "https://visual.systems")!
    let updater: Updater

    /// Without the last number, which is always zero.
    private var version: String { updater.version.replacing(/\.0$/, with: "") }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("Console ")
            TextLink(title: "v\(version)", url: updater.changes)
            Text(" by ")
            TextLink(title: "VisualSystem™", url: Self.maker)
        }
        .font(Theme.Typeface.detail)
        .frame(maxWidth: .infinity)
    }
}

/// A link in a line of text. Fainter than the text around it until hovered.
private struct TextLink: View {
    let title: String
    let url: URL
    @State private var hovering = false

    var body: some View {
        Button {
            NSWorkspace.shared.open(url)
        } label: {
            Text(title)
                .opacity(hovering ? 1 : Theme.Palette.link)
                .contentShape(Rectangle().inset(by: -Theme.Space.tight))
        }
        .buttonStyle(Press())
        .onHover { hovering = $0 }
        .animation(Theme.Motion.hover, value: hovering)
        .accessibilityAddTraits(.isLink)
        .accessibilityHint(url.host() ?? "")
    }
}
