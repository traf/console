import AppKit
import SwiftUI

/// What's in the window beside the panel, which comes and goes where it stands. It fades in from a little smaller, held
/// at the edge facing its row, so nothing crosses the panel and the gap between them never moves.
final class PeekCard: NSView {
    var onClosed: () -> Void = {}
    private var isOpen = false
    /// How far it's there: 0 is out of sight, 1 is full size.
    private var presence = Glide()
    /// The point that stays put.
    private var anchor = CGPoint.zero
    private var link: CADisplayLink?

    init(_ content: NSView, size: CGSize) {
        super.init(frame: CGRect(origin: .zero, size: size))
        wantsLayer = true
        content.frame = bounds
        addSubview(content)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    /// Without an `anchor` it keeps the one it has, such as when its row is gone.
    func show(isOpen: Bool, anchor: CGPoint?) {
        self.isOpen = isOpen
        if let anchor { self.anchor = anchor }
        // On its way out, clicks are for what's behind it.
        window?.ignoresMouseEvents = !isOpen
        draw()
        guard link == nil else { return }
        link = displayLink(target: self, selector: #selector(step))
        link?.add(to: .main, forMode: .common)
    }

    /// Turned around halfway, it goes on from where it is.
    @objc private func step(_ link: CADisplayLink) {
        let isThere = presence.move(
            to: isOpen ? 1 : 0, with: isOpen ? Theme.Motion.focus : Theme.Motion.leave,
            for: link.targetTimestamp - link.timestamp, limit: 1)
        draw()
        guard isThere else { return }
        stop()
        if !isOpen { onClosed() }
    }

    /// A display link holds on to its view, and with it the page, until it's told to stop.
    func stop() {
        link?.invalidate()
        link = nil
    }

    private func draw() {
        guard let layer, let window else { return }
        let presence = max(presence.value, 0)
        let isStill = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let scale = isStill ? 1 : Theme.Motion.peekScale + (1 - Theme.Motion.peekScale) * presence
        // The transform works from the layer's own anchor, wherever AppKit put it.
        let x = anchor.x - bounds.width * layer.anchorPoint.x, y = anchor.y - bounds.height * layer.anchorPoint.y
        CATransaction.begin()
        // Layers would otherwise trail behind with animations of their own.
        CATransaction.setDisableActions(true)
        layer.sublayerTransform = CATransform3DTranslate(
            CATransform3DScale(CATransform3DMakeTranslation(x, y, 0), scale, scale, 1), -x, -y, 0)
        CATransaction.commit()
        window.alphaValue = min(presence / Theme.Motion.peekSolid, 1)
        // It follows the card's outline.
        window.invalidateShadow()
    }
}
