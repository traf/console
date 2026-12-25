import AppKit
import CoreImage
import SceneKit

/// What the display shows: a clear desktop with its menu bar, and the panel built from the app's own pixels. In points,
/// with the origin 253.5 below the panel's top; the display runs from (-1274, -692) to (238, 290).
final class Desk {
    let scene = SCNScene(), panel = SCNNode(), bar = SCNNode(), page = SCNNode()
    static let w: CGFloat = 360, top: CGFloat = 253.5, tall: CGFloat = 528, band: CGFloat = 68, barY: CGFloat = 278, density: CGFloat = 6
    /// The color the art is drawn on.
    static let ground = gray(0.067)

    /// One picture of several, each fading in over the last.
    final class Stack {
        let node = SCNNode(), states: [SCNNode]
        init(_ images: [CGImage]) { states = images.map { let h = CGFloat($0.height) / density; return plane($0, CGFloat($0.width) / density, h, 0, -h / 2) }; for s in states { node.addChildNode(s) } }
        /// `k` is how much each shows. The one before stays behind it, so nothing shows through on the way.
        func show(_ k: [Double]) { let last = k.lastIndex { $0 >= 1 } ?? 0; for (i, s) in states.enumerated() { s.opacity = k[i]; s.isHidden = k[i] <= 0 || i < last } }
    }

    let power: Stack, tools: Stack, interface: Stack, activity: Stack, looks: Stack, peek = SCNNode(), mirror = plane(nil, w, tall), light: SCNNode, header: SCNNode
    let knob: SCNNode, green: SCNNode, spinner = plane(Desk.spokes, 12, 12), capsule: SCNNode, icon: SCNNode, icons = [load("../../launch/art/icon"), load("../../launch/art/icon-zap")]
    let menus = SCNNode(), clock: SCNNode, cursor: SCNNode, rest = SCNNode(), wall: SCNNode

    /// macOS draws its switches in grey for a window that isn't in front, so they're drawn over here.
    static func pill(_ c: CGColor, _ w: CGFloat, _ h: CGFloat) -> CGImage { canvas(w, h, 24) { $0.addPath(round(CGRect(x: 0, y: 0, width: w, height: h), h / 2)); $0.setFillColor(c); $0.fillPath() } }
    static let on = color(48, 209, 88)
    static func switched(_ i: CGImage, _ cards: [(CGFloat, CGFloat, Bool)]) -> CGImage {
        let h = CGFloat(i.height) / density
        return canvas(CGFloat(i.width) / density, h, density) { c in
            c.draw(i, in: CGRect(x: 0, y: 0, width: CGFloat(i.width) / density, height: h))
            // From a card's top right: 12 in, on the icon's line.
            for (x, y, isOn) in cards { let mid = CGPoint(x: x + 160 - 30, y: h - y - 22), s = CGRect(x: mid.x - 18, y: mid.y - 8, width: 36, height: 16)
                c.addPath(round(s, 8)); c.setFillColor(isOn ? on : gray(0.17)); c.fillPath(); c.addPath(round(CGRect(x: mid.x + (isOn ? 6 : -6) - 10.5, y: mid.y - 6.5, width: 21, height: 13), 6.5)); c.setFillColor(gray(1)); c.fillPath() }
        }
    }
    static let spokes = canvas(12, 12, 24) { c in
        c.translateBy(x: 6, y: 6); c.setLineCap(.round); c.setLineWidth(1.3)
        for i in 0..<8 { c.setStrokeColor(gray(1, 0.64 - 0.07 * Double(i))); c.move(to: CGPoint(x: 0, y: 2.6)); c.addLine(to: CGPoint(x: 0, y: 4.8)); c.strokePath(); c.rotate(by: .pi / 4) }
    }
    /// The panel's edge and corners, around whatever is on it.
    static func framed(_ draw: (CGContext, CGRect) -> Void) -> CGImage {
        let whole = CGRect(x: 0, y: 0, width: w, height: tall)
        return canvas(w, tall, density) { c in
            c.addPath(round(whole, 16)); c.clip(); c.setFillColor(ground); c.fill(whole); draw(c, whole); c.addPath(round(whole.insetBy(dx: 0.5, dy: 0.5), 15.5)); c.setStrokeColor(gray(1, 0.12)); c.setLineWidth(1); c.strokePath()
        }
    }

    init() {
        let grid = [(CGFloat(0), CGFloat(21)), (168, 21), (0, 133), (168, 133)], flip = { (i: Int, on: Bool) in (grid[i].0, grid[i].1, on) }
        panel.addChildNode(plane(Desk.framed { _, _ in }, Desk.w, Desk.tall, 0, Desk.top - Desk.tall / 2))
        interface = Stack([Desk.switched(load("interface-off"), [flip(0, false), flip(1, true), flip(2, false), flip(3, false)]), Desk.switched(load("interface-on"), [flip(0, false), flip(1, true), flip(2, false), flip(3, false)])])
        activity = Stack((0..<5).map { load("activity-\($0)") }); power = Stack([Desk.switched(load("power"), [flip(0, true), flip(1, false)])])
        // Picked up, the section is on a card of its own.
        let lifted = load("tools-lifted"); tools = Stack([load("tools"), canvas(344, 141, Desk.density) { c in let r = CGRect(x: 0, y: 0, width: 344, height: 141); c.addPath(round(r, 10)); c.clip(); c.draw(lifted, in: r) }]); tools.states[1].position.y += 8
        for s in [interface, activity, power, tools] { page.addChildNode(s.node) }; panel.addChildNode(page)
        // The one switch that moves.
        green = plane(Desk.pill(Desk.on, 36, 16), 36, 16, 134, -155); knob = plane(Desk.pill(gray(1), 21, 13), 21, 13, 128, -155)
        let track = plane(Desk.pill(gray(0.17), 36, 16), 36, 16, 134, -155); track.renderingOrder = green.renderingOrder; for n in [track, green, knob] { interface.node.addChildNode(n) }
        layer += 1; green.renderingOrder = layer; layer += 1; knob.renderingOrder = layer
        spinner.position = SCNVector3(146, -313, 0); layer += 1; spinner.renderingOrder = layer; activity.node.addChildNode(spinner)
        // The page fades out under the header, and at the panel's foot for as long as there's more below.
        page.enumerateHierarchy { n, _ in n.geometry?.firstMaterial?.shaderModifiers = [.fragment: "#pragma arguments\nfloat foot;\n#pragma transparent\n#pragma body\nfloat y = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).y;\nfloat low = 1.0 - clamp((y - \(Desk.top - Desk.tall)) / foot, 0.0, 1.0);\n_output.color *= clamp((\(Desk.top) - y) / \(Desk.band), 0.0, 1.0) * (1.0 - low * low);"] }
        let title = load("header"); header = plane(canvas(Desk.w - 32, 32, Desk.density) { $0.draw(title, in: CGRect(x: -16, y: -14, width: Desk.w, height: 60)) }, Desk.w - 32, 32, 0, Desk.top - 30); panel.addChildNode(header)
        looks = Stack(["mono", "dot-0", "dot-1", "dot-2", "dot-3"].map { name in Desk.framed { c, r in
            c.draw(load(name), in: r); let fade = CGGradient(colorsSpace: rgb, colors: (0...8).map { let q = 1 - Double($0) / 8; return Desk.ground.copy(alpha: q * q)! } as CFArray, locations: (0...8).map { CGFloat($0) / 8 })!
            c.drawLinearGradient(fade, start: .zero, end: CGPoint(x: 0, y: 80), options: []) } }); looks.node.position.y = Desk.top; panel.addChildNode(looks.node)
        // A theme comes down the panel like a blind.
        for s in looks.states { s.geometry!.firstMaterial!.shaderModifiers = [.fragment: "#pragma arguments\nfloat edge;\n#pragma transparent\n#pragma body\nfloat y = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).y;\n_output.color *= clamp((y - edge) / 12.0, 0.0, 1.0);"]; s.geometry!.firstMaterial!.setValue(Float(-9999), forKey: "edge") }
        mirror.position = SCNVector3(0, Desk.top - Desk.tall / 2, 0); layer += 1; mirror.renderingOrder = layer; panel.addChildNode(mirror)

        // The peek: macOS's popover, beside the panel and pointing at its row.
        let art = load("peek"), size = CGSize(width: 496, height: CGFloat(art.height) / Desk.density), tip: CGFloat = 12, aim = size.height / 2 - 60
        peek.addChildNode(plane(canvas(size.width + tip, size.height, Desk.density) { c in
            let r = CGRect(origin: .zero, size: size), edge = CGMutablePath(); edge.addPath(round(r.insetBy(dx: 0.5, dy: 0.5), 20)); let arrow = CGMutablePath(); arrow.addLines(between: [CGPoint(x: size.width - 2, y: aim + 14), CGPoint(x: size.width + tip - 1, y: aim), CGPoint(x: size.width - 2, y: aim - 14)]); arrow.closeSubpath()
            let shape = edge.union(arrow); c.addPath(shape); c.setFillColor(Desk.ground); c.fillPath(); c.saveGState(); c.addPath(round(r, 20)); c.clip(); c.draw(art, in: r); c.restoreGState(); c.addPath(shape); c.setStrokeColor(gray(1, 0.14)); c.setLineWidth(1); c.strokePath()
        }, size.width + tip, size.height, -(size.width + tip) / 2, size.height / 2 - aim))

        wall = plane(canvas(1512, 982, 1) { c in
            let steps = (0...24).map { Double($0) / 24 }, tone = { (r: Double) in let v = 0.03 + 0.4 * pow(1 - r, 2.2); return CGColor(srgbRed: v * 0.95, green: v * 0.98, blue: v * 1.05, alpha: 1) }
            let g = CGGradient(colorsSpace: rgb, colors: steps.map(tone) as CFArray, locations: steps.map { CGFloat($0) })!
            c.translateBy(x: 700, y: -120); c.scaleBy(x: 1.5, y: 1); c.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 900, options: .drawsAfterEndLocation)
        }, 1512, 982, -518, -201); wall.renderingOrder = -10
        capsule = plane(Desk.pill(gray(0.17), 38, 24), 38, 24); icon = plane(icons[1], 20, 18, 1)
        clock = plane(canvas(170, 18, 12) { c in c.textPosition = CGPoint(x: 0, y: 5); CTLineDraw(line("Mon Jun 9  9:41 PM", Desk.system(.medium), gray(0.92)), c) }, 170, 18, 181); cursor = plane(Desk.arrow, 28, 40)
        bar.position = SCNVector3(0, Desk.barY, 0); for n in [capsule, icon, rest] { bar.addChildNode(n) }; rest.addChildNode(clock); rest.addChildNode(menus)
        for (name, x) in [("wifi", 40.0), ("switch.2", 74.0)] { let (i, s) = symbol(name, 13); rest.addChildNode(plane(i, s.width, s.height, x)) }
        do { let (i, s) = symbol("apple.logo", 14); rest.addChildNode(plane(i, s.width, s.height, -1248)) }
        var x: CGFloat = -1226
        for (n, name) in ["Finder", "File", "Edit", "View", "Go", "Window", "Help"].enumerated() {
            let l = line(name, Desk.system(n == 0 ? .bold : .medium), gray(0.92)), w = ceil(width(l)), t = plane(canvas(w, 18, 8) { c in c.textPosition = CGPoint(x: 0, y: 5); CTLineDraw(l, c) }, w, 18, x + w / 2); (n == 0 ? rest : menus).addChildNode(t); x += w + 20
        }
        light = plane(canvas(8, 8, 1) { $0.setFillColor(gray(1)); $0.fill(CGRect(x: 0, y: 0, width: 8, height: 8)) }, 1512, 982, -518, -201)
        scene.background.contents = NSColor.black
        for n in [wall, bar, panel, peek, cursor, light] { scene.rootNode.addChildNode(n) }; cursor.renderingOrder = 9998; light.renderingOrder = 9999
    }
    static func system(_ w: NSFont.Weight, _ size: CGFloat = 13) -> CTFont { CTFontCreateWithFontDescriptor(NSFont.monospacedDigitSystemFont(ofSize: size, weight: w).fontDescriptor, size, nil) }
    /// The Mac's own pointer, at its own size.
    static let arrow: CGImage = { _ = NSApplication.shared; return NSCursor.arrow.image.representations.max { $0.pixelsWide < $1.pixelsWide }!.cgImage(forProposedRect: nil, context: nil, hints: nil)! }()
    /// The pointer's tip.
    func point(_ x: Double, _ y: Double) { cursor.position = SCNVector3(x + 9, y - 15, 0) }
    /// `down` is how far each theme has come, from 0 to 1.
    func wear(mono: Double, dot: Double, colors: [Double]) {
        for (s, k) in zip(looks.states, [mono, dot]) { s.geometry!.firstMaterial!.setValue(Float(mix(Double(Desk.top), Double(Desk.top - Desk.tall) - 12, k)), forKey: "edge") }
        looks.show([mono > 0 ? 1 : 0, dot > 0 && dot < 1 ? 0.9999 : dot] + colors); page.isHidden = mono >= 1; header.isHidden = page.isHidden
    }
    private var foot = 0.0
    func scroll(_ y: Double, end: Double) {
        page.position.y = CGFloat(y); let next = min(80, max(16, 16 + end - y)); guard next != foot else { return }; foot = next
        page.enumerateHierarchy { n, _ in n.geometry?.firstMaterial?.setValue(Float(next), forKey: "foot") }
    }

    // MARK: Mirror
    /// Nobody in particular, sitting in the dark, lit from one side by a screen.
    private static let room: CGImage = {
        let c = canvas(940, 528, 2) { c in
            let r = CGRect(x: 0, y: 0, width: 940, height: 528); c.setFillColor(gray(0.09)); c.fill(r)
            let glow = { (x: CGFloat, y: CGFloat, size: CGFloat, v: CGFloat) in c.drawRadialGradient(CGGradient(colorsSpace: rgb, colors: [gray(1, v), gray(1, v * 0.3), gray(1, 0)] as CFArray, locations: [0, 0.4, 1])!, startCenter: CGPoint(x: x, y: y), startRadius: 0, endCenter: CGPoint(x: x, y: y), endRadius: size, options: []) }
            glow(620, 380, 520, 0.44); c.setFillColor(gray(1, 0.34)); for i in 0..<2 { for j in 0..<2 { c.fill(CGRect(x: 580 + CGFloat(i) * 62, y: 330 + CGFloat(j) * 84, width: 56, height: 78)) } }
        }
        return soft(c, 22)
    }()
    private static let person: CGImage = {
        // Down the right side from the crown, then mirrored: hair, ear, jaw, neck and shoulder.
        let half: [(CGFloat, CGFloat)] = [(34, 420), (60, 396), (70, 360), (70, 330), (77, 326), (77, 300), (68, 290), (60, 262), (44, 238), (38, 226), (39, 196), (62, 172), (128, 150), (186, 112), (214, 40), (222, -60)]
        let points = half.map { CGPoint(x: 470 + $0.0, y: $0.1) } + half.reversed().map { CGPoint(x: 470 - $0.0, y: $0.1) }, shape = CGMutablePath(), n = points.count
        let mid = { (i: Int) in CGPoint(x: (points[i % n].x + points[(i + 1) % n].x) / 2, y: (points[i % n].y + points[(i + 1) % n].y) / 2) }
        shape.move(to: mid(0)); for i in 1...n { shape.addQuadCurve(to: mid(i), control: points[i % n]) }; shape.closeSubpath()
        let side = canvas(940, 528, 1) { c in c.drawLinearGradient(CGGradient(colorsSpace: rgb, colors: [gray(1, 0), gray(1)] as CFArray, locations: [0, 1])!, start: CGPoint(x: 450, y: 0), end: CGPoint(x: 550, y: 0), options: .drawsAfterEndLocation) }.alpha
        let flat = canvas(940, 528, 2) { c in
            c.addPath(shape); c.clip(); c.drawLinearGradient(CGGradient(colorsSpace: rgb, colors: [gray(0.05), gray(0.1), gray(0.24), gray(0.5)] as CFArray, locations: [0, 0.44, 0.74, 1])!, start: CGPoint(x: 360, y: 220), end: CGPoint(x: 600, y: 300), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            // The window behind catches one side.
            c.setShadow(offset: .zero, blur: 36, color: gray(1, 0.7)); c.translateBy(x: 3, y: 1); let outside = CGMutablePath(); outside.addRect(CGRect(x: -400, y: -400, width: 1800, height: 1400)); outside.addPath(shape); c.clip(to: CGRect(x: 0, y: 0, width: 940, height: 528), mask: side); c.addPath(outside); c.setFillColor(gray(0.8)); c.fillPath(using: .evenOdd)
        }
        return soft(flat, 2.4)
    }()
    private static func soft(_ i: CGImage, _ r: Double) -> CGImage { let a = CIImage(cgImage: i); return CIContext().createCGImage(a.clampedToExtent().applyingGaussianBlur(sigma: r), from: a.extent, format: .RGBA8, colorSpace: rgb)! }
    private static let buttons = load("ratio"), frost = Desk.soft(Desk.room, 30)
    private var seen = ""
    /// `r` is the picture's frame on the panel, from its bottom left. `focus` is 0 for all frost, 1 for sharp.
    func reflect(_ r: CGRect?, corner: CGFloat, focus: Double, controls: Double, _ t: Double) {
        mirror.isHidden = r == nil; guard let r else { return }; let key = "\(r)\(corner)\(focus)\(controls)\((t * 60).rounded())"; guard key != seen else { return }; seen = key
        mirror.set(canvas(Desk.w, Desk.tall, 4) { c in
            c.addPath(round(r, min(corner, r.width / 2, r.height / 2))); c.clip(); let s = max(r.width / 940, r.height / 528) * (1 + 0.16 * (1 - focus)), at = { (x: CGFloat, y: CGFloat, k: CGFloat) in CGRect(x: r.midX - 470 * s * k + x, y: r.midY - 264 * s * k + y, width: 940 * s * k, height: 528 * s * k) }
            c.draw(Desk.room, in: at(0, 0, 1)); c.draw(Desk.person, in: at(4 * sin(t * 1.7) - 2, 2 * sin(t * 2.6) - 6, 1.02)); if focus < 1 { c.setAlpha(1 - focus); c.draw(Desk.frost, in: at(0, 0, 1)) }
            c.setAlpha(controls); if controls > 0 { c.draw(Desk.buttons, in: CGRect(x: r.maxX - 16 - 84, y: r.maxY - 16 - 28, width: 84, height: 28)) }; c.setAlpha(1)
            c.addPath(round(r.insetBy(dx: 0.5, dy: 0.5), max(1, min(corner, r.width / 2, r.height / 2) - 0.5))); c.setStrokeColor(gray(1, 0.12)); c.setLineWidth(1); c.strokePath()
        })
    }
}
