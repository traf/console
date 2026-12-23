import AVFoundation
import ConsoleKit
import SwiftUI

/// The picture itself. It moves every frame rather than through SwiftUI, whose clipping and scaling don't reach live
/// video. The video keeps its full size and is only scaled, so it never has to be laid out again on the way.
///
/// It starts as frosted glass, and comes into focus once the camera has a picture.
final class StageView: NSView {
    var onClick: () -> Void = {}
    var onClosed: () -> Void = {}
    private(set) var isOpen = false
    private var isLive = false

    private var morph: Morph
    /// 1 is all frost, 0 is sharp.
    private var blur = Glide(1)
    private var link: CADisplayLink?

    private let picture = NSView()
    private let video: AVCaptureVideoPreviewLayer
    private let frost = NSVisualEffectView()
    private let button: NSView

    /// `home` and `full` are places in a view of `size`.
    init(video: AVCaptureVideoPreviewLayer, size: CGSize, home: CGRect, full: CGRect) {
        self.video = video
        morph = Morph(home: home, full: full, isStill: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        button = NSHostingView(rootView: CloseButton())
        super.init(frame: CGRect(origin: .zero, size: size))
        wantsLayer = true
        picture.wantsLayer = true
        picture.layer?.masksToBounds = true
        picture.layer?.cornerCurve = .continuous
        picture.layer?.backgroundColor = Theme.Palette.video.cgColor
        video.videoGravity = .resizeAspectFill
        video.bounds = CGRect(origin: .zero, size: full.size)
        picture.layer?.addSublayer(video)
        frost.material = Theme.Palette.blur
        frost.blendingMode = .withinWindow
        frost.state = .active
        picture.addSubview(frost)
        addSubview(picture)
        // It's always on video, whatever macOS's own mode is.
        button.appearance = Appearance.dark.native
        button.frame = CGRect(
            x: full.maxX - Theme.Space.edge - Theme.Size.control,
            y: full.maxY - Theme.Space.edge - Theme.Size.control,
            width: Theme.Size.control, height: Theme.Size.control)
        addSubview(button)
        setAccessibilityLabel("Mirror")
        draw()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    func show(isOpen: Bool, isLive: Bool) {
        self.isOpen = isOpen
        self.isLive = isLive
        guard link == nil else { return }
        link = displayLink(target: self, selector: #selector(step))
        link?.add(to: .main, forMode: .common)
    }

    @objc private func step(_ link: CADisplayLink) {
        let time = link.targetTimestamp - link.timestamp
        let isThere = morph.move(open: isOpen, for: time)
        let isFocused = blur.move(to: isOpen && isLive ? 0 : 1, with: Theme.Motion.focus, for: time)
        draw()
        // Out of sight is enough: the frost doesn't have to finish.
        guard isThere, isFocused || !isOpen else { return }
        link.invalidate()
        self.link = nil
        if !isOpen { onClosed() }
    }

    private func draw() {
        CATransaction.begin()
        // Layers would otherwise trail behind with animations of their own.
        CATransaction.setDisableActions(true)
        let frame = morph.frame, full = morph.full.size
        picture.frame = frame
        picture.alphaValue = morph.opacity
        picture.layer?.cornerRadius = morph.corner
        // Just big enough to cover its frame, and settling back as it comes into focus.
        let scale = max(frame.width / full.width, frame.height / full.height)
        let zoom = morph.isStill ? 1 : 1 + Theme.Motion.zoom * blur.value
        video.position = CGPoint(x: frame.width / 2, y: frame.height / 2)
        video.setAffineTransform(CGAffineTransform(scaleX: scale * zoom, y: scale * zoom))
        frost.frame = picture.bounds
        frost.alphaValue = blur.value
        // Last in, first out.
        button.alphaValue = max(0, 1 - (1 - morph.slowest) / Theme.Motion.landing)
        CATransaction.commit()
    }

    // MARK: Clicks

    /// A click anywhere closes it, the button included, even before the window has the keyboard.
    override func hitTest(_ point: NSPoint) -> NSView? { self }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        // The second half of a double click on the card isn't meant for this.
        if event.clickCount == 1 { onClick() }
    }

    override func accessibilityPerformPress() -> Bool {
        onClick()
        return true
    }
}

/// Shows that it closes. The click itself is the view's, since anywhere will do.
private struct CloseButton: View {
    var body: some View { IconButton(icon: .crossMedium, label: "Close") {}.accessibilityHidden(true) }
}
