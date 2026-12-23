import AVFoundation
import AppKit
import ConsoleKit
import Testing

@testable import Console

/// The mirror's picture, without a camera.
@MainActor
struct StageTests {
    private let size = CGSize(width: 939, height: 640)
    private let home = CGRect(x: 516, y: 312, width: 160, height: 104)
    private let panel = CGRect(x: 400, y: 112, width: 360, height: 528)
    private var shapes: [Ratio: CGRect] {
        let screen = CGRect(origin: .zero, size: size)
        return Dictionary(uniqueKeysWithValues: Ratio.allCases.map { ($0, panel.covered(by: $0, within: screen)) })
    }

    private func open(_ ratio: Ratio) -> StageView {
        let view = StageView(
            video: AVCaptureVideoPreviewLayer(), size: size, home: home, shapes: shapes, ratio: ratio)
        view.show(isOpen: true, isLive: true)
        settle(view)
        return view
    }

    private func settle(_ view: StageView) { for _ in 0..<240 { view.move(for: 1.0 / 120) } }

    private func click(_ view: StageView, _ x: CGFloat, _ y: CGFloat) {
        let event = NSEvent.mouseEvent(
            with: .leftMouseDown, location: CGPoint(x: x, y: y), modifierFlags: [], timestamp: 0, windowNumber: 0,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
        event.map(view.mouseDown)
    }

    @Test func takesEveryShape() {
        let view = open(.auto)
        var picked: [Ratio] = []
        view.onResize = { picked.append($0) }
        #expect(view.subviews[0].frame == panel)
        for ratio in Ratio.allCases {
            view.pick(ratio)
            settle(view)
            #expect(view.subviews[0].frame == shapes[ratio])
        }
        // It was Auto already.
        #expect(picked == Array(Ratio.allCases.dropFirst()))
    }

    @Test func onlyTheDropdownDoesNotClose() {
        let view = open(.auto)
        var closes = 0
        view.onClick = { closes += 1 }
        let button = StageControls.button(in: panel)
        #expect(view.hitTest(CGPoint(x: button.midX, y: button.midY)) !== view)
        #expect(view.hitTest(CGPoint(x: panel.midX, y: panel.midY)) === view)
        click(view, panel.midX, panel.midY)
        #expect(closes == 1)
    }

    @Test func opensInTheShapeItWasLeft() { #expect(open(.wide).subviews[0].frame == shapes[.wide]) }

    @Test func remembersTheShape() throws {
        let name = "StageTests.shape"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let video = Video(defaults: defaults) { _ in }
        #expect(video.ratio == .auto)
        video.ratio = .square
        #expect(Video(defaults: defaults) { _ in }.ratio == .square)
    }

    @Test func clicksBesideThePictureAreNotForIt() {
        #expect(open(.auto).hitTest(CGPoint(x: 100, y: 200)) == nil)
    }
}
