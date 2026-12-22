import Testing

@testable import Hide

/// Which lines of macOS's log mean the Protection Override icon is back.
struct IconWatcherTests {
    @Test func theIconAppearing() {
        #expect(
            IconWatcher.isShown(
                in: """
                    2026-12-22 12:06:17.507 Df AXVisualSupportAgent[789:2178] \
                    [com.apple.accessibility.AXVisualSupportAgent:DisplayInUsePresentation] \
                    Showing the menu extra (reason: hiddenBySource)
                    """))
    }

    @Test func theFilterItselfIsNotTheIcon() {
        #expect(
            !IconWatcher.isShown(
                in: """
                    Filtering the log data using "process == "AXVisualSupportAgent" AND \
                    composedMessage CONTAINS "Showing the menu extra""
                    Timestamp               Ty Process[PID:TID]
                    """))
    }
}
