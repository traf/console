import Activity
import AppKit
import ConsoleKit
import Hide
import Stim
import Storage
import SwiftUI

/// The menu bar app. Its panel is a `MenuBarExtra` window, so macOS places it, highlights the icon while it's
/// open and closes it on a click elsewhere, the same as its own menu bar items.
@main
struct ConsoleApp: App {
    @NSApplicationDelegateAdaptor private var console: Console

    var body: some Scene {
        MenuBarExtra {
            Root(utilities: console.utilities, login: console.login, updater: console.updater, guide: console.guide)
        } label: {
            MenuBarIcon(utilities: console.utilities)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class Console: NSObject, NSApplicationDelegate {
    /// Every utility, in panel order. Adding one is a module under `Sources/Utilities` plus a line here. Made on
    /// first use, after the check below, so a copy that steps aside never starts anything.
    lazy var utilities: [any Utility] = [Stim(), Hide(), Activity(), Storage()]
    lazy var login = Login()
    lazy var updater = Updater { [unowned self] in
        guide.permission == nil && NSApp.modalWindow == nil && utilities.allSatisfy(\.isIdle)
    }
    lazy var guide = Guide()

    /// One menu bar icon only: of two copies (a login launch racing a manual one, a rebuild), the later one steps
    /// aside, before it starts anything. Both checking at once still leaves exactly one.
    override init() {
        let me = NSRunningApplication.current
        let order = { (app: NSRunningApplication) in (app.launchDate ?? .distantPast, app.processIdentifier) }
        let isLater = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            .contains { $0 != me && !$0.isTerminated && order($0) < order(me) }
        if isLater { exit(0) }
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Permission.presenter = guide
    }

    /// Quit waits for every utility to release what it holds, and is cancelled if one can't.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task {
            do {
                for utility in utilities { try await utility.shutdown() }
                sender.reply(toApplicationShouldTerminate: true)
            } catch {
                sender.reply(toApplicationShouldTerminate: false)
                updater.cancel()
                NSApp.activate()
                let alert = NSAlert()
                alert.messageText = "Console can’t quit yet"
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
        }
        return .terminateLater
    }
}
