import AppKit
import ConsoleKit

/// Where things are in System Settings, for the permission guide to point at. Window frames can be read without
/// any permission; what's inside is measured from Settings on macOS 27.3, whose window has a fixed width and any
/// height. Every layout helper returns nil where that measurement might not hold, so the guide never points at the
/// wrong thing.
@MainActor
enum SystemSettings {
    struct Windows {
        var main: NSRect?
        /// A dialog over the main window, such as one asking for a password.
        var dialog: NSRect?
    }

    private static let id = "com.apple.systempreferences"

    static var isFrontmost: Bool { NSWorkspace.shared.frontmostApplication?.bundleIdentifier == id }

    /// Opens a permission's page and waits for it to settle. A Settings that's just launching scrolls the row to
    /// a different spot than one already open, so the link is opened again once its window is up.
    static func open(_ permission: Permission) async {
        permission.openPane()
        let deadline = ContinuousClock.now + .seconds(4)
        var last: NSRect?
        while ContinuousClock.now < deadline, !Task.isCancelled {
            let now = windows().main
            if now != nil, now == last { break }
            last = now
            try? await Task.sleep(for: .milliseconds(200))
        }
        try? await Task.sleep(for: .milliseconds(800))
        guard !Task.isCancelled else { return }
        permission.openPane()
        try? await Task.sleep(for: .milliseconds(400))
    }

    static func windows() -> Windows {
        var found = Windows()
        var plain: [NSRect] = []
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.processIdentifier,
            let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID),
            let windows = list as? [[CFString: Any]], let primary = NSScreen.screens.first
        else { return found }
        for window in windows where window[kCGWindowOwnerPID] as? pid_t == pid {
            guard let bounds = window[kCGWindowBounds] as? NSDictionary,
                let frame = CGRect(dictionaryRepresentation: bounds), let layer = window[kCGWindowLayer] as? Int
            else { continue }
            // Window lists count down from the primary screen's top; AppKit counts up.
            let flipped = NSRect(
                x: frame.minX, y: primary.frame.maxY - frame.maxY, width: frame.width, height: frame.height)
            if layer == 0 { plain.append(flipped) }
        }
        // By width, because a dialog can be taller than a short main window.
        found.main = plain.max { $0.width < $1.width }
        if let main = found.main {
            found.dialog = plain.first { $0.width < main.width && $0.height >= dialogMinHeight && $0.intersects(main) }
        }
        return found
    }

    // MARK: - Layout

    private static let dialogMinHeight: CGFloat = 100
    private static let mainWidth: CGFloat = 740
    /// The link scrolls the row to the same spot up to about 960 points. In a taller window the page runs out of
    /// room to scroll, sooner on Macs with fewer settings below the row, so this leaves a margin.
    private static let rowMaxHeight: CGFloat = 800

    /// Settings as it was measured: macOS 27.3 or later in its major version. Text sizes depend on the language.
    private static let isMeasured: Bool = {
        guard #available(macOS 27.3, *) else { return false }
        return ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 27
            && Locale.preferredLanguages.first?.hasPrefix("en") == true
    }()

    /// The app's row in Login Items, where its link scrolls it, right under the toolbar.
    static func switchRow(in main: NSRect) -> NSRect? {
        guard isMeasured, main.width == mainWidth, main.height <= rowMaxHeight else { return nil }
        return rect(in: main, left: 252, right: 20, top: 54, height: 50)
    }

    /// The middle of the switch at the end of a row.
    static func switchCenter(in main: NSRect) -> CGFloat { main.minX + 692 }

    /// The page itself: right of the sidebar, under the toolbar with its back button.
    static func page(in main: NSRect) -> NSRect {
        rect(in: main, left: 232, right: 0, top: 52, height: main.height - 52)
    }

    private static func rect(
        in window: NSRect, left: CGFloat, right: CGFloat, top: CGFloat, height: CGFloat
    ) -> NSRect {
        NSRect(
            x: window.minX + left, y: window.maxY - top - height, width: window.width - left - right, height: height)
    }
}
