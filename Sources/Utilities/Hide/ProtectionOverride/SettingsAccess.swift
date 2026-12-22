import ConsoleKit
import Foundation
import os

/// Access to just the two settings Protection Override changes. The user picks each one once, so Console never needs
/// Full Disk Access.
@MainActor
enum SettingsAccess {
    static let permission = Permission.picking(name: "settings access", check: { isGranted }, ask: request)

    nonisolated private static let controlCenterFolder =
        "Library/Group Containers/group.com.apple.controlcenter/Library/Preferences"

    /// Control Center's settings, with the "Allow in the Menu Bar" list.
    private static let controlCenter = PickedLocation(
        id: "controlCenter", path: controlCenterFolder, title: "Allow Menu Bar Settings",
        message: "Click Allow. Console only changes whether the Protection Override icon shows.")
    /// Accessibility's settings, with the apps whose Live Activity is hidden.
    private static let accessibility = PickedLocation(
        id: "liveActivities", path: "Library/Preferences/\(LiveActivities.domain).plist",
        title: "Allow Live Activity Settings",
        message: "Click Allow. Console only hides the Protection Override Live Activity.")

    nonisolated static var isGranted: Bool { canReadControlCenter && canWriteLiveActivities }

    /// Looking inside also brings up macOS's "access data from other apps" prompt, when it has one to show.
    nonisolated static var canReadControlCenter: Bool {
        let folder = FileManager.default.homeDirectoryForCurrentUser.appending(path: controlCenterFolder)
        return (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) != nil
    }

    /// Reading always works, so only a write can tell: a key of our own, removed right after. The answer is kept for
    /// a while, since asking starts two processes.
    nonisolated static var canWriteLiveActivities: Bool {
        if let answer = lastAnswer.withLock({ $0 }), answer.expires > .now { return answer.canWrite }
        let key = "ConsoleAccessCheck"
        let canWrite = Defaults.run(["write", LiveActivities.domain, key, "-bool", "true"]) != nil
        if canWrite { Defaults.run(["delete", LiveActivities.domain, key]) }
        lastAnswer.withLock { $0 = Answer(canWrite: canWrite, expires: .now + .seconds(30)) }
        return canWrite
    }

    private struct Answer {
        let canWrite: Bool
        let expires: ContinuousClock.Instant
    }
    nonisolated private static let lastAnswer = OSAllocatedUnfairLock<Answer?>(initialState: nil)

    /// Asks for what's missing, one dialog at a time. Cancelling one skips the rest.
    private static func request() {
        defer { lastAnswer.withLock { $0 = nil } }
        if !canReadControlCenter, !controlCenter.pick() { return }
        if !canWriteLiveActivities { _ = accessibility.pick() }
    }

    /// Uses what the user picked before.
    static func restore() {
        controlCenter.reopen()
        accessibility.reopen()
    }
}
