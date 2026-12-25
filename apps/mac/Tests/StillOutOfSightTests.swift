import SwiftUI
import Testing

@testable import Console

/// Which readings roll to a new value: only the ones that show. On a page of the panel, in a window that's never shown.
@MainActor
struct StillOutOfSightTests {
    /// Two readings, further apart than the page is tall.
    @MainActor @Observable
    final class Readings {
        var value = 0
        var scroll = ScrollPosition(edge: .top)
        var isPageShowing = true
        /// The readings drawn with the newest value, and whether they rolled to it.
        @ObservationIgnored var rolled: [String: Bool] = [:]
    }

    private struct Reading: View {
        let name: String
        let readings: Readings

        var body: some View {
            Text("\(readings.value)")
                .transaction { readings.rolled[name] = $0.animation != nil }
                .textTransition(readings.value)
                .frame(height: Theme.Size.card)
                .stillOutOfSight()
        }
    }

    private struct Page: View {
        @Bindable var readings: Readings

        var body: some View {
            PageScroll(
                position: $readings.scroll, isShowing: readings.isPageShowing, away: Theme.Size.panel,
                resize: { _ in }
            ) {
                VStack(spacing: 2 * Theme.Size.panelMaxHeight) {
                    Reading(name: "top", readings: readings)
                    Reading(name: "bottom", readings: readings)
                }
            }
        }
    }

    private let readings = Readings()
    private let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: Theme.Size.panel, height: Theme.Size.panelMaxHeight),
        styleMask: .borderless, backing: .buffered, defer: true)

    init() {
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Page(readings: readings))
    }

    /// Whether these are the ones that roll to a new value, once the page has caught up with what just changed.
    private func onlyRolls(_ names: Set<String>) async -> Bool {
        for _ in 0..<100 {
            readings.rolled = [:]
            readings.value += 1
            try? await Task.sleep(for: .milliseconds(20))
            if readings.rolled.count == 2, Set(readings.rolled.filter(\.value).keys) == names { return true }
        }
        return false
    }

    @Test func rollsWhatShows() async {
        #expect(await onlyRolls(["top"]))
        readings.scroll.scrollTo(edge: .bottom)
        #expect(await onlyRolls(["bottom"]))
    }

    @Test func rollsUnderTheHeader() async {
        readings.scroll.scrollTo(y: Theme.Size.card + Theme.Size.header * 2)
        #expect(await onlyRolls([]))
        readings.scroll.scrollTo(y: Theme.Size.card + Theme.Size.header / 2)
        #expect(await onlyRolls(["top"]))
    }

    @Test func rollsNothingOnAPageThatLeft() async {
        #expect(await onlyRolls(["top"]))
        readings.isPageShowing = false
        #expect(await onlyRolls([]))
        readings.isPageShowing = true
        #expect(await onlyRolls(["top"]))
    }
}
