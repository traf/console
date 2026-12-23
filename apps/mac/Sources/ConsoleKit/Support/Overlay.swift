import AppKit

/// A clear window over everything, menu bar included, such as live video or the flashlight. It never brings Console to
/// the front, so the app you were in is still there afterwards.
open class Overlay: NSPanel {
    private let takesKeys: Bool

    public init(at frame: NSRect, takesKeys: Bool = true) {
        self.takesKeys = takesKeys
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .screenSaver
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        setFrame(frame, display: false)
    }

    override public var canBecomeKey: Bool { takesKeys }

    /// macOS would keep it below the menu bar.
    override public func constrainFrameRect(_ frame: NSRect, to screen: NSScreen?) -> NSRect { frame }
}
