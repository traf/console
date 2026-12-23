// For the same reason as in `Feed`.
@preconcurrency import AVFoundation
import ConsoleKit
import Observation

/// A live camera preview over the whole panel. It runs only while the mirror is open, and
/// nothing is recorded.
@MainActor
@Observable
final class Mirror {
    let video: Video
    private let access: PermissionRequest
    @ObservationIgnored private let feed: any Feed
    private var problem: String?
    /// Since it was opened.
    @ObservationIgnored private var failures = 0
    static let retries = 3

    init(feed: any Feed, permission: Permission) {
        self.feed = feed
        access = PermissionRequest(permission)
        video = Video { session in Task { await feed.stop(session) } }
    }

    var isOn: Bool { video.isOpen || access.isWaiting }

    var notices: [Notice] {
        (access.isWaiting ? [access.notice { [weak self] in await self?.open() }] : [])
            + (problem.map { [Notice($0)] } ?? [])
    }

    func prepare() { Task { await feed.prepare() } }

    func end() {
        access.cancel()
        video.end()
    }

    func toggle() {
        problem = nil
        if access.isWaiting {
            access.cancel()
        } else if video.isOpen {
            video.close()
        } else {
            access.ask { [weak self] in await self?.open() }
        }
    }

    /// Opens right away, and the picture follows once the camera has started.
    private func open() async {
        // Cameras can take a moment to be found, such as right after Console opens or the lid does.
        for _ in 0..<10 where !feed.isAvailable { try? await Task.sleep(for: .milliseconds(100)) }
        guard feed.isAvailable else { return problem = "No camera found" }
        failures = 0
        await start(video.open())
    }

    private func start(_ session: AVCaptureSession) async {
        do {
            try await feed.start(session) { [weak self] error in Task { await self?.recover(session, from: error) } }
            video.show(session)
        } catch { await recover(session, from: error) }
    }

    /// Tries again with a new session, a little later each time, and only then gives up.
    private func recover(_ session: AVCaptureSession, from error: any Error) async {
        Log.camera.error("Camera stopped: \(error, privacy: .public)")
        await feed.stop(session)
        failures += 1
        if failures <= Self.retries {
            try? await Task.sleep(for: .milliseconds(200 * failures))
            if let next = video.replace(session) { await start(next) }
        } else if video.isOpen {
            problem = "The camera stopped. Try again"
            video.close()
        }
    }
}
