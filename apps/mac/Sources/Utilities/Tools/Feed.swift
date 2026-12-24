// Apple hasn't marked sessions safe to pass along, though starting them off the main thread is what it recommends.
@preconcurrency import AVFoundation
import ConsoleKit

/// What fills a session with video. Tests use a made-up one, so they never turn on a real camera.
protocol Feed: Sendable {
    @MainActor var isAvailable: Bool { get }
    /// Gets ready to start sooner, without turning the camera on.
    func prepare() async
    /// Returns once there's a picture. `failed` is called when the video ends by itself later on.
    func start(_ session: AVCaptureSession, failed: @escaping @MainActor @Sendable (any Error) -> Void) async throws
    func stop(_ session: AVCaptureSession) async
}

/// The Mac's camera, or whichever one macOS prefers now, such as an iPhone nearby. Starting and stopping block until
/// the camera answers, so both run on a queue of their own.
actor CameraFeed: Feed {
    private let queue = DispatchSerialQueue(label: "systems.visual.console.camera")
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private var session: AVCaptureSession?
    private var errors: (any NSObjectProtocol)?
    private var preferred: PreferredCamera?

    @MainActor var isAvailable: Bool { Self.camera != nil }

    /// The one macOS prefers. It says there's none until it has looked, which the first question starts, so until then
    /// it's the default one, and `follow` moves to the preferred one.
    private static var camera: AVCaptureDevice? {
        AVCaptureDevice.systemPreferredCamera ?? AVCaptureDevice.default(for: .video)
    }

    /// The first connection to a camera takes a tenth of a second, and later ones almost nothing. Not before Console may
    /// use it, since macOS would ask, and not an iPhone, which might react to it.
    func prepare() {
        guard session == nil, AVCaptureDevice.authorizationStatus(for: .video) == .authorized,
            let camera = Self.camera, !camera.isContinuityCamera
        else { return }
        _ = try? AVCaptureDeviceInput(device: camera)
    }

    func start(_ session: AVCaptureSession, failed: @escaping @MainActor @Sendable (any Error) -> Void) async throws {
        guard !session.isRunning else { return }
        if let old = self.session, old !== session { stop(old) }
        self.session = session
        try connect()
        let picture = FirstPicture(in: session)
        session.connections.forEach { $0.mirror() }
        session.startRunning()
        guard session.isRunning else { throw Problem("The camera is busy") }
        errors = NotificationCenter.default.addObserver(
            forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: nil
        ) { note in
            let error = note.userInfo?[AVCaptureSessionErrorKey] as? any Error ?? Problem("Unknown")
            Task { await failed(error) }
        }
        preferred = PreferredCamera { [weak self] in Task { await self?.follow() } }
        // It may have changed while this one started.
        follow()
        await picture.arrived()
    }

    func stop(_ session: AVCaptureSession) {
        session.stopRunning()
        // Another one may have started in the meantime.
        guard session === self.session else { return }
        self.session = nil
        errors.map(NotificationCenter.default.removeObserver)
        errors = nil
        preferred = nil
    }

    /// The camera went away, or a better one arrived.
    private func follow() {
        guard let session, session.isRunning else { return }
        do {
            try connect()
            session.connections.forEach { $0.mirror() }
        } catch { Log.camera.error("Couldn't change camera: \(error)") }
    }

    private func connect() throws {
        guard let session, let camera = Self.camera else { throw Problem("No camera found") }
        let old = session.inputs
        guard (old.first as? AVCaptureDeviceInput)?.device != camera else { return }
        let input = try AVCaptureDeviceInput(device: camera)
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        old.forEach(session.removeInput)
        guard session.canAddInput(input) else {
            old.forEach(session.addInput)
            throw Problem("The camera can't be used")
        }
        session.addInput(input)
    }
}

/// Waits for a camera's first picture, which comes most of a second after it starts. It looks at nothing in it, and
/// stops listening right after.
private final class FirstPicture: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    /// Longer than any camera takes, in case one never says.
    private static let patience = DispatchTimeInterval.seconds(2)
    private let pictures: AsyncStream<Void>
    private let arrival: AsyncStream<Void>.Continuation

    init(in session: AVCaptureSession) {
        (pictures, arrival) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
        super.init()
        let output = AVCaptureVideoDataOutput()
        guard session.canAddOutput(output) else {
            arrival.finish()
            return
        }
        output.setSampleBufferDelegate(self, queue: DispatchQueue(label: "systems.visual.console.camera.first"))
        session.addOutput(output)
    }

    func arrived() async {
        // A timer, since Swift 6.2 can't compile a task here. Finishing after the picture came does nothing.
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.patience) { [arrival] in arrival.finish() }
        for await _ in pictures { break }
    }

    func captureOutput(
        _ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection
    ) {
        connection.isEnabled = false
        arrival.yield()
    }
}

/// Hears when macOS prefers another camera. It's a property of the class, which only the older kind of observing reaches.
private final class PreferredCamera: NSObject {
    private static let key = "systemPreferredCamera"
    private let changed: @Sendable () -> Void

    init(changed: @escaping @Sendable () -> Void) {
        self.changed = changed
        super.init()
        AVCaptureDevice.self.addObserver(self, forKeyPath: Self.key, options: [], context: nil)
    }

    deinit { AVCaptureDevice.self.removeObserver(self, forKeyPath: Self.key) }

    override func observeValue(
        forKeyPath path: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?,
        context: UnsafeMutableRawPointer?
    ) { changed() }
}
