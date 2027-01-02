import Activity
import AppKit
import ConsoleKit
import Hide
import Stim
import Storage
import SwiftUI
import Tools
import Usage

/// The menu bar app. Its panel is a `MenuBarExtra` window, so macOS places it, highlights the icon while it's
/// open and closes it on a click elsewhere, the same as its own menu bar items.
@main
struct ConsoleApp: App {
    @NSApplicationDelegateAdaptor private var console: Console

    var body: some Scene {
        MenuBarExtra {
            Root(
                utilities: console.utilities, login: console.login, updater: console.updater, guide: console.guide,
                hotkey: console.hotkey, phone: console.phone)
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
    lazy var utilities: [any Utility] = [Stim(), Tools(), Hide(), Activity(), Usage(), Storage()]
    lazy var login = Login()
    lazy var updater = Updater(
        host: .init(
            isIdle: { [unowned self] in
                guide.permission == nil && NSApp.modalWindow == nil && utilities.allSatisfy(\.isIdle)
            },
            resumption: { [unowned self] in resumption },
            quit: { [unowned self] in await quit() }))
    lazy var guide = Guide()
    lazy var hotkey = Hotkey()
    lazy var phone = Phone(remote: Remote(stim: utilities.first { $0 is Stim }!))
    /// One for every card with live video.
    private lazy var stages = utilities.flatMap(\.cards).compactMap(\.video).map { Stage($0) }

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
        Cursor.allowBehindOtherApps()
        Permission.presenter = guide
        Scripting.utilities = utilities
        _ = stages
        phone.resume()
        hotkey.start { [guide] in
            if let close = guide.closePanel { close() } else { MenuBarItem.open() }
        }
        resume()
    }

    /// Everything is let go of already, so quitting has nothing to wait for.
    private var isReleased = false

    /// Quit waits for every utility to release what it holds, and is cancelled if one can't.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if isReleased { return .terminateNow }
        Task { sender.reply(toApplicationShouldTerminate: await release()) }
        return .terminateLater
    }

    /// Quits from a task, for an update. `terminate` there would block the main queue while it waits, and the release
    /// it waits for needs that queue, so everything is released first.
    private func quit() async -> Bool {
        guard await release() else { return false }
        NSApp.terminate(nil)
        return true
    }

    private func release() async -> Bool {
        do {
            for utility in utilities { try await utility.shutdown() }
            isReleased = true
        } catch {
            // Once whoever asked to quit has heard it isn't happening.
            RunLoop.main.perform { MainActor.assumeIsolated { Self.explain(error) } }
        }
        return isReleased
    }

    private static func explain(_ error: any Error) {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Console can’t quit yet"
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }

    /// Console reopens after an update with what was running in its launch arguments, as `-resume.Power stim`.
    private var resumption: [String] {
        utilities.flatMap { utility in utility.resumption.map { ["-resume.\(utility.name)", $0] } ?? [] }
    }

    private func resume() {
        let arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        for utility in utilities {
            if let value = arguments["resume.\(utility.name)"] as? String { utility.resume(value) }
        }
    }
}
