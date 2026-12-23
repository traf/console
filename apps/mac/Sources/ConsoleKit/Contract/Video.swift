import AVFoundation
import AppKit
import Observation

/// Live video that a card opens over the whole panel, instead of being a switch. The utility opens it and runs the
/// camera; the app draws it, growing out of the card and back into it.
@MainActor @Observable
public final class Video {
    /// The picture, for as long as it's open or on its way back.
    public private(set) var layer: AVCaptureVideoPreviewLayer?
    public private(set) var isOpen = false
    /// There's a picture to show. Cameras take a moment to start.
    public private(set) var isLive = false
    /// Kept for next time.
    public var ratio: Ratio { didSet { defaults.set(ratio.rawValue, forKey: Self.ratioKey) } }
    @ObservationIgnored private let defaults: UserDefaults
    private static let ratioKey = "video.ratio"
    /// Where its card is on the panel.
    @ObservationIgnored public weak var card: NSView?
    /// It's out of sight, so its session can stop.
    @ObservationIgnored private let ended: @MainActor (AVCaptureSession) -> Void

    public init(defaults: UserDefaults = .standard, ended: @escaping @MainActor (AVCaptureSession) -> Void) {
        self.defaults = defaults
        self.ended = ended
        ratio = defaults.string(forKey: Self.ratioKey).flatMap(Ratio.init) ?? .auto
    }

    /// Gives back the session to fill. Each time it's a new one, with the picture connected before the camera starts:
    /// connecting it to one that's starting, or was used before, makes macOS refuse to run it.
    public func open() -> AVCaptureSession {
        isOpen = true
        if let session = layer?.session { return session }
        let session = AVCaptureSession()
        layer = AVCaptureVideoPreviewLayer(session: session)
        return session
    }

    /// Swaps a session that failed for a new one, and gives it back to fill. Nothing if it was closed or already swapped.
    public func replace(_ session: AVCaptureSession) -> AVCaptureSession? {
        guard isOpen, let layer, session === layer.session else { return nil }
        isLive = false
        let session = AVCaptureSession()
        layer.session = session
        return session
    }

    /// The picture has arrived. Not if it was closed, or closed and opened again, while starting.
    public func show(_ session: AVCaptureSession) {
        guard isOpen, session === layer?.session else { return }
        layer?.connection?.mirror()
        isLive = true
    }

    public func close() { isOpen = false }

    /// The app has it out of sight, not just on its way there.
    public func end() {
        isOpen = false
        isLive = false
        guard let session = layer?.session else { return }
        layer = nil
        ended(session)
    }
}

public extension AVCaptureConnection {
    /// Shows it the way a mirror would, whichever camera it is. Each change of camera makes a new connection.
    func mirror() {
        guard isVideoMirroringSupported else { return }
        automaticallyAdjustsVideoMirroring = false
        isVideoMirrored = true
    }
}
