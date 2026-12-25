import SwiftUI
import Testing

@testable import Console

/// A dropdown on a page of the panel, in a window that's never shown.
@MainActor
struct DropdownTests {
    @MainActor @Observable
    final class Settings {
        var appearance = Appearance.system
        var isOpen = false
        var scroll = ScrollPosition(edge: .top)
        var isPageShowing = true
    }

    private struct Page: View {
        @Bindable var settings: Settings

        var body: some View {
            PageScroll(
                position: $settings.scroll, isShowing: settings.isPageShowing, away: Theme.Size.panel,
                resize: { _ in }
            ) {
                Text("Appearance")
                    .dropdown("Appearance", choice: $settings.appearance, isOpen: $settings.isOpen) { _ in EmptyView() }
            }
        }
    }

    private let settings = Settings()
    private let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: Theme.Size.panel, height: Theme.Size.panelMaxHeight),
        styleMask: .borderless, backing: .buffered, defer: true)

    init() {
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Page(settings: settings))
    }

    @Test func closesWhenItsPageLeaves() async {
        try? await Task.sleep(for: .milliseconds(100))
        settings.isOpen = true
        try? await Task.sleep(for: .milliseconds(100))
        #expect(settings.isOpen)
        settings.isPageShowing = false
        for _ in 0..<200 where settings.isOpen { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(!settings.isOpen)
    }
}
