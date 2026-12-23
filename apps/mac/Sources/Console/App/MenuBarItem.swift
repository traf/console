import AppKit
import ConsoleKit

/// Clicks Console's own menu bar icon. `MenuBarExtra` has no way to open its window from code.
@MainActor
enum MenuBarItem {
    static func open() {
        // One for every screen and space. Only those in sight are on a screen.
        let windows = NSApp.windows.filter { $0.responds(to: Selector(("statusItem"))) && $0.screen != nil }
        guard let window = windows.first(where: { $0.screen == .main }) ?? windows.first,
            let item = window.value(forKey: "statusItem") as? NSStatusItem
        else { return Log.panel.error("Couldn't find Console's menu bar icon") }
        // From macOS 27 the menu bar opens it, and a click on the button does nothing.
        let request = Selector(("_requestExpandedInterfaceSession"))
        if item.responds(to: request) { item.perform(request) } else { item.button?.performClick(nil) }
    }
}
