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
    var onResize: (Ratio) -> Void = { _ in }
    private(set) var isOpen = false
    private var isLive = false
    private var ratio: Ratio

    private var morph: Morph
    /// Where it is in each shape.
    private let shapes: [Ratio: CGRect]
    /// The shape it's changing from, and how far along it is.
    private var before: CGRect
    private var change = Glide(1)
    /// 1 is all frost, 0 is sharp.
    private var blur = Glide(1)
    private var link: CADisplayLink?

    private let picture = NSView()
    private let video: AVCaptureVideoPreviewLayer
    private let frost = NSVisualEffectView()
    private let controls: StageControls.State
    private let buttons: StageControlsView

    /// `home` and `shapes` are places in a view of `size`.
    init(video: AVCaptureVideoPreviewLayer, size: CGSize, home: CGRect, shapes: [Ratio: CGRect], ratio: Ratio) {
        self.video = video
        self.shapes = shapes
        self.ratio = ratio
        before = shapes[ratio] ?? home
        morph = Morph(
            home: home, full: before, homeCorner: Look.picked.radius,
            isStill: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        controls = StageControls.State(ratio: ratio)
        buttons = StageControlsView(rootView: StageControls(state: controls))
        // It's given its size, and never asks for one.
        buttons.sizingOptions = []
        super.init(frame: CGRect(origin: .zero, size: size))
        wantsLayer = true
        picture.wantsLayer = true
        picture.layer?.masksToBounds = true
        picture.layer?.cornerCurve = .continuous
        picture.layer?.backgroundColor = Theme.Palette.video.cgColor
        video.videoGravity = .resizeAspectFill
        // Always the whole picture, big enough for every shape. Most only show the middle of it.
        let whole = Ratio.wide.value ?? 1
        let height = shapes.values.map { max($0.height, $0.width / whole) }.max() ?? size.height
        video.bounds = CGRect(x: 0, y: 0, width: height * whole, height: height)
        picture.layer?.addSublayer(video)
        frost.material = Theme.Palette.blur
        frost.blendingMode = .withinWindow
        frost.state = .active
        picture.addSubview(frost)
        addSubview(picture)
        // It's always on video, whatever macOS's own mode is.
        buttons.appearance = Appearance.dark.native
        addSubview(buttons)
        setAccessibilityLabel("Mirror")
        setAccessibilityCustomActions(
            Ratio.allCases.map { ratio in
                NSAccessibilityCustomAction(name: "Aspect ratio \(ratio.name)") { [weak self] in
                    self?.pick(ratio)
                    return true
                }
            })
        controls.pick = { [weak self] in self?.pick($0) }
        draw()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    func show(isOpen: Bool, isLive: Bool) {
        self.isOpen = isOpen
        self.isLive = isLive
        if !isOpen { controls.isPicking = false }
        guard link == nil else { return }
        link = displayLink(target: self, selector: #selector(step))
        link?.add(to: .main, forMode: .common)
    }

    func pick(_ next: Ratio) {
        guard next != ratio else { return }
        ratio = next
        controls.ratio = next
        before = morph.full
        change = Glide(morph.isStill ? 1 : 0)
        onResize(next)
        show(isOpen: isOpen, isLive: isLive)
    }

    /// False when it wasn't open.
    func closeDropdown() -> Bool {
        defer { controls.isPicking = false }
        return controls.isPicking
    }

    @objc private func step(_ link: CADisplayLink) { move(for: link.targetTimestamp - link.timestamp) }

    func move(for time: TimeInterval) {
        let isSized = change.move(to: 1, with: Theme.Motion.focus, for: time, limit: 1)
        morph.full = before.moved(to: shapes[ratio] ?? before, by: change.value)
        let isThere = morph.move(open: isOpen, for: time)
        let isFocused = blur.move(to: isOpen && isLive ? 0 : 1, with: Theme.Motion.focus, for: time)
        draw()
        // Out of sight is enough: the frost doesn't have to finish.
        guard isThere, isFocused && isSized || !isOpen else { return }
        link?.invalidate()
        link = nil
        if !isOpen { onClosed() }
    }

    private func draw() {
        CATransaction.begin()
        // Layers would otherwise trail behind with animations of their own.
        CATransaction.setDisableActions(true)
        let frame = morph.frame, full = video.bounds.size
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
        buttons.frame = morph.full
        buttons.alphaValue = max(0, 1 - (1 - morph.slowest) / Theme.Motion.landing)
        CATransaction.commit()
    }

    // MARK: Clicks

    /// A click anywhere on it closes it, but for the dropdown, even before the window has the keyboard. While that's
    /// open, a click beside it only closes the dropdown.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let place = convert(point, from: superview)
        guard picture.frame.contains(place) else { return nil }
        let isForControls = controls.isPicking || StageControls.button(in: buttons.frame).contains(place)
        return isOpen && isForControls ? buttons.hitTest(place) ?? buttons : self
    }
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
