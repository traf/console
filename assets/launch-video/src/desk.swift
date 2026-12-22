import AppKit
import SceneKit

/// What the display shows: a desktop with its menu bar, and the panel built from the app's own pixels. In points,
/// with the origin 253.5 below the panel's top; the display runs from (-1274, -692) to (238, 290).
final class Desk {
    let scene = SCNScene(), panel = SCNNode(), bar = SCNNode(), stuff = SCNNode()
    static let w: CGFloat = 360, top: CGFloat = 253.5, tall: CGFloat = 520, band: CGFloat = 68, barY: CGFloat = 278
    /// What scrolls inside the panel, under its header.
    let page = SCNNode()

    final class Card {
        let node = SCNNode(), off: SCNNode, on: SCNNode, green: SCNNode?, knob: SCNNode?, sheen: SCNNode, center: CGPoint
        init(_ off: CGImage, _ lit: CGImage?, _ r: CGRect, toggles: Bool) {
            center = Desk.spot(r)
            self.off = plane(off, r.width, r.height); node.addChildNode(self.off); on = plane(lit ?? off, r.width, r.height); node.addChildNode(on)
            sheen = plane(Desk.sheen, r.width, r.height); node.addChildNode(sheen)
            sheen.geometry!.firstMaterial!.diffuse.wrapS = .clampToBorder; sheen.geometry!.firstMaterial!.diffuse.borderColor = NSColor.clear
            let mask = canvas(160, 104, 8) { $0.addPath(round(CGRect(x: 0, y: 0, width: 160, height: 104), 10)); $0.setFillColor(gray(1)); $0.fillPath() }
            sheen.geometry!.firstMaterial!.transparent.contents = mask
            if toggles {
                let sx = r.width / 2 - 12 - 18, sy = r.height / 2 - 12 - 10
                let pill = { (c: CGColor, w: CGFloat, h: CGFloat) in plane(canvas(w, h, 24) { $0.addPath(round(CGRect(x: 0, y: 0, width: w, height: h), h / 2)); $0.setFillColor(c); $0.fillPath() }, w, h, sx, sy) }
                node.addChildNode(pill(gray(0.17), 36, 16)); green = pill(color(48, 209, 88), 36, 16); knob = pill(gray(1), 21, 13)
                node.addChildNode(green!); node.addChildNode(knob!); knobX = sx
            } else { green = nil; knob = nil }
            node.position = SCNVector3(center.x, center.y, 0); state(-1, 0)
        }
        private var knobX: CGFloat = 0
        /// `since` is seconds since it was switched on (negative is off); `press` is 0...1.
        func state(_ since: Double, _ press: Double = 0) {
            let k = spring(since); on.opacity = CGFloat(min(1, max(0, k))); off.opacity = 1 - on.opacity; green?.opacity = on.opacity
            knob?.position.x = knobX + CGFloat(mix(-6, 6, k)); node.size(1 - 0.05 * press)
            let s = p(since, 0, 0.7); sheen.isHidden = s <= 0 || s >= 1
            sheen.geometry!.firstMaterial!.diffuse.contentsTransform = SCNMatrix4MakeTranslation(CGFloat(mix(1.1, -1.1, outCubic(s))), 0, 0)
        }
        static func press(_ t: Double, _ at: Double) -> Double { smooth(p(t, at - 0.1, at - 0.02)) * (1 - spring(t - at, 0.3, 0.6)) }
    }
    static let sheen = canvas(160, 104, 4) { c in
        c.translateBy(x: 80, y: 52); c.rotate(by: -0.42)
        let g = CGGradient(colorsSpace: rgb, colors: [gray(1, 0), gray(1, 0.07), gray(1, 0)] as CFArray, locations: [0, 0.5, 1])!
        c.drawLinearGradient(g, start: CGPoint(x: -46, y: 0), end: CGPoint(x: 46, y: 0), options: [])
    }

    let stim: Card, plus: Card, desktop: Card, override: Card, memory: Card, cpu: Card, disk: Card, junk: Card
    let readings: [Reading], apps: List, clear: List
    let capsule: SCNNode, icon: SCNNode, icons = [load("icon"), load("icon-zap"), load("icon-bolt")]
    let pill = SCNNode(), clock: SCNNode, cursor: SCNNode, rest = SCNNode(), wall: SCNNode
    var files: [SCNNode] = []

    /// The middle of something on the page, given where it sits from the page's top left.
    static func spot(_ r: CGRect) -> CGPoint { CGPoint(x: r.midX - w / 2, y: top - band - r.midY) }

    /// A card's second line, whose number rolls when it changes, as the app's text does.
    final class Reading {
        let node = plane(nil, 136, 18); private var key = ""
        func show(_ a: String, _ b: String, _ k: Double) {
            let now = "\(a)|\(b)|\(k)"; guard now != key else { return }; key = now
            node.set(canvas(136, 18, 10) { c in
                let split = { (s: String) in let i = s.firstIndex { !$0.isNumber } ?? s.endIndex; return (String(s[..<i]), String(s[i...])) }, font = geist(12, 400), from = split(a), to = split(b); c.clip(to: CGRect(x: 0, y: 1, width: 136, height: 16)); var x = [CGFloat](repeating: 0, count: 2)
                for (i, (s, v, y)) in [(from.0, 1 - k, -10 * k), (to.0, k, 10 * (1 - k))].enumerated() { let l = line(s, font, gray(0.53, v)); x[i] = width(l); if v > 0 { c.textPosition = CGPoint(x: 0, y: 5 - y); CTLineDraw(l, c) } }
                c.textPosition = CGPoint(x: mix(x[0], x[1], k), y: 5); CTLineDraw(line(to.1, font, gray(0.53)), c)
            })
        }
    }

    /// A list, drawn by the app in each of its states: resting, pointed at, busy, and after.
    final class List {
        let node = SCNNode(), states: [SCNNode], spinner = plane(Desk.spokes, 12, 12)
        init(_ name: String, _ r: CGRect) {
            states = (0..<4).map { plane(forLight(load("\(name)-\($0)")), r.width, r.height) }; for s in states { node.addChildNode(s) }; layer += 1; spinner.renderingOrder = layer; node.addChildNode(spinner)
            let c = Desk.spot(r); node.position = SCNVector3(c.x, c.y, 0); spinner.position = SCNVector3(r.width / 2 - 18, r.height / 2 - 24, 0)
        }
        func show(_ t: Double, over: Double, click: Double, done: Double) {
            let k = [1, p(t, over, over + 0.08), p(t, click + 0.04, click + 0.12), smooth(p(t, done, done + 0.3))]
            for i in 0..<4 { states[i].opacity = k[i] * (i < 3 ? 1 - k[i + 1] : 1); states[i].isHidden = states[i].opacity <= 0 }
            spinner.opacity = states[2].opacity; spinner.isHidden = states[2].isHidden; spinner.eulerAngles.z = -(t * 10).rounded(.down) * .pi / 4
        }
    }
    static let spokes = canvas(12, 12, 24) { c in
        c.translateBy(x: 6, y: 6); c.setLineCap(.round); c.setLineWidth(1.3)
        for i in 0..<8 { c.setStrokeColor(gray(1, 0.64 - 0.07 * Double(i))); c.move(to: CGPoint(x: 0, y: 2.6)); c.addLine(to: CGPoint(x: 0, y: 4.8)); c.strokePath(); c.rotate(by: .pi / 4) }
    }

    init() {
        let off = forLight(load("page-off")), on = forLight(load("page-on")), size = CGSize(width: Desk.w, height: CGFloat(off.height) / 8)
        let at = { (x: CGFloat, y: CGFloat) in CGRect(x: x, y: y, width: 160, height: 104) }, rects = [CGFloat(21), 170, 319, 720].flatMap { [at(16, $0), at(184, $0)] }, lists = [CGRect(x: 16, y: 431, width: 328, height: 244), CGRect(x: 16, y: 832, width: 328, height: 195)]
        let crop = { (i: CGImage, r: CGRect) in i.cropping(to: CGRect(x: r.minX * 8, y: r.minY * 8, width: r.width * 8, height: r.height * 8))! }
        let whole = CGRect(x: 0, y: 0, width: Desk.w, height: Desk.tall)
        panel.addChildNode(plane(canvas(Desk.w, Desk.tall, 8) { c in
            c.addPath(round(whole, 16)); c.clip(); c.setFillColor(gray(0.067)); c.fill(whole); c.draw(load("panel"), in: whole); c.addPath(round(whole.insetBy(dx: 0.5, dy: 0.5), 15.5)); c.setStrokeColor(gray(1, 0.12)); c.setLineWidth(1); c.strokePath()
        }, Desk.w, Desk.tall, 0, Desk.top - Desk.tall / 2))
        // Section headings: the page with everything else taken out.
        page.addChildNode(plane(canvas(size.width, size.height, 8) { c in c.draw(off, in: CGRect(origin: .zero, size: size)); for r in rects + lists { c.clear(CGRect(x: r.minX, y: size.height - r.maxY, width: r.width, height: r.height)) } }, size.width, size.height, 0, Desk.top - Desk.band - size.height / 2))
        let card = { (i: Int, t: Bool) in Card(crop(off, rects[i]), t ? crop(on, rects[i]) : nil, rects[i], toggles: t) }
        stim = card(0, true); plus = card(1, true); desktop = card(2, true); override = card(3, true); memory = card(4, false); cpu = card(5, false); disk = card(6, false); junk = card(7, false)
        apps = List("apps", lists[0]); clear = List("junk", lists[1]); readings = (0..<4).map { _ in Reading() }
        wall = plane(canvas(1512, 982, 1) { c in
            let steps = (0...24).map { Double($0) / 24 }, tone = { (r: Double) in let v = 0.03 + 0.4 * pow(1 - r, 2.2); return CGColor(srgbRed: v * 0.95, green: v * 0.98, blue: v * 1.05, alpha: 1) }
            let g = CGGradient(colorsSpace: rgb, colors: steps.map(tone) as CFArray, locations: steps.map { CGFloat($0) })!
            c.translateBy(x: 700, y: -120); c.scaleBy(x: 1.5, y: 1); c.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 900, options: .drawsAfterEndLocation)
        }, 1512, 982, -518, -201); wall.renderingOrder = -10
        capsule = plane(canvas(38, 24, 16) { $0.addPath(round(CGRect(x: 0, y: 0, width: 38, height: 24), 12)); $0.setFillColor(gray(0.17)); $0.fillPath() }, 38, 24)
        icon = plane(icons[0], 20, 18, 1)
        clock = plane(nil, 170, 18, 181); cursor = plane(Desk.arrow, 28, 40)
        for c in [stim, plus, desktop, override, memory, cpu, disk, junk] { page.addChildNode(c.node) }; page.addChildNode(apps.node); page.addChildNode(clear.node); panel.addChildNode(page)
        for (c, r) in zip([memory, cpu, disk, junk], readings) { r.node.position = SCNVector3(0, -31, 0.2); layer += 1; r.node.renderingOrder = layer; c.node.addChildNode(r.node) }
        // The page fades out under the header and at the panel's foot.
        page.enumerateHierarchy { n, _ in n.geometry?.firstMaterial?.shaderModifiers = [.fragment: "#pragma transparent\n#pragma body\nfloat y = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).y;\n_output.color *= clamp((\(Desk.top) - y) / \(Desk.band), 0.0, 1.0) * clamp((y - \(Desk.top - Desk.tall)) / 16.0, 0.0, 1.0);"] }
        panel.addChildNode(plane(forLight(canvas(Desk.w, 60, 8) { c in
            let b = CGRect(x: 316, y: 16, width: 28, height: 28); c.addEllipse(in: b); c.setFillColor(gray(1, 0.07)); c.fillPath(); c.addEllipse(in: b.insetBy(dx: 0.5, dy: 0.5)); c.setStrokeColor(gray(1, 0.14)); c.setLineWidth(1); c.strokePath(); c.draw(load("header"), in: CGRect(x: 0, y: 0, width: Desk.w, height: 60))
        }), Desk.w, 60, 0, Desk.top - 30))

        bar.position = SCNVector3(0, Desk.barY, 0)
        for n in [capsule, icon, rest] { bar.addChildNode(n) }; rest.addChildNode(clock)
        for (name, x) in [("wifi", 40.0), ("switch.2", 74.0)] { let (i, s) = symbol(name, 13); rest.addChildNode(plane(i, s.width, s.height, x)) }
        do { let (i, s) = symbol("apple.logo", 14); rest.addChildNode(plane(i, s.width, s.height, -1248)) }
        var x: CGFloat = -1226
        for (n, name) in ["Finder", "File", "Edit", "View", "Go", "Window", "Help"].enumerated() {
            let l = line(name, Desk.system(n == 0 ? .bold : .medium), gray(0.92)), w = ceil(width(l)); rest.addChildNode(plane(canvas(w, 18, 8) { c in c.textPosition = CGPoint(x: 0, y: 5); CTLineDraw(l, c) }, w, 18, x + w / 2)); x += w + 20
        }
        pill.position = SCNVector3(-60, 0, 0); bar.addChildNode(pill)
        pill.addChildNode(plane(canvas(50, 24, 20) { c in
            c.addPath(round(CGRect(x: 0.6, y: 0.6, width: 48.8, height: 22.8), 11.4)); c.setFillColor(color(4, 8, 18)); c.setStrokeColor(color(24, 62, 128)); c.setLineWidth(1.2); c.drawPath(using: .fillStroke)
            c.saveGState(); let r = CGRect(x: 7, y: 4, width: 16, height: 16); c.clip(to: r, mask: load("override").alpha); c.setFillColor(color(52, 130, 247)); c.fill(r); c.restoreGState()
            let l = line("2", CTFontCreateWithFontDescriptor(NSFont.systemFont(ofSize: 13, weight: .semibold).fontDescriptor, 13, nil), gray(1)); c.textPosition = CGPoint(x: 32, y: 7.4); CTLineDraw(l, c)
        }, 50, 24))

        // Clutter for the Desktop card to clear.
        let icon = { (n: String, v: CGFloat) in symbol(n, 44, .regular, v) }, folder = icon("folder.fill", 0.34), doc = icon("doc.fill", 0.46), photo = icon("photo.fill", 0.4)
        // 0 folder, 1 document, 2 picture. No two alike, as on a real desktop.
        let names: [(String, Int)] = [("Projects", 0), ("final", 1), ("Screenshot 1", 2), ("Receipts", 0), ("Notes", 1), ("final_v2", 1), ("Screenshot 2", 2), ("Old stuff", 0), ("Invoice", 1), ("IMG_0412", 2), ("untitled folder", 0), ("final_final", 1),
            ("Mockup", 2), ("Contract", 1), ("Archive", 0), ("Screenshot 3", 2), ("Taxes", 0), ("To do", 1), ("Moodboard", 2), ("untitled folder 2", 0), ("Resume", 1), ("Logo idea", 2), ("misc", 0), ("final_final_v2", 1), ("Screenshot 4", 2)]
        precondition(Set(names.map(\.0)).count == names.count)
        for i in 0..<30 where ![5, 11, 16, 23, 27].contains(i) {
            let n = SCNNode(); n.position = SCNVector3(-1212 + CGFloat(i / 5) * 134, 196 - CGFloat(i % 5) * 158, 0); let (name, kind) = names[files.count]
            let (image, s) = [folder, doc, photo][kind]; n.addChildNode(plane(image, s.width, s.height))
            let l = line(name, Desk.system(.medium, 12), gray(0.86)); n.addChildNode(plane(canvas(120, 16, 6) { c in c.textPosition = CGPoint(x: 60 - width(l) / 2, y: 4); CTLineDraw(l, c) }, 120, 16, 0, -40)); files.append(n); stuff.addChildNode(n)
        }
        scene.background.contents = NSColor.black
        for n in [wall, stuff, bar, panel, cursor] { scene.rootNode.addChildNode(n) }; cursor.renderingOrder = 9999
        time("Mon Jun 9  9:41 PM")
    }
    static func system(_ w: NSFont.Weight, _ size: CGFloat = 13) -> CTFont { CTFontCreateWithFontDescriptor(NSFont.monospacedDigitSystemFont(ofSize: size, weight: w).fontDescriptor, size, nil) }
    /// The Mac's own pointer, at its own size.
    static let arrow: CGImage = { _ = NSApplication.shared; return NSCursor.arrow.image.representations.max { $0.pixelsWide < $1.pixelsWide }!.cgImage(forProposedRect: nil, context: nil, hints: nil)! }()
    /// The pointer's tip.
    func point(_ x: Double, _ y: Double) { cursor.position = SCNVector3(x + 9, y - 15, 0) }
    private var now = ""
    func time(_ s: String) { guard s != now else { return }; now = s; clock.set(canvas(170, 18, 12) { c in c.textPosition = CGPoint(x: 0, y: 5); CTLineDraw(line(s, Desk.system(.medium), gray(0.92)), c) }) }
    func badge(_ i: Int) { icon.set(icons[i]) }
}
extension CGImage {
    /// Its alpha as a mask.
    var alpha: CGImage {
        let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
        c.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height)); return c.makeImage()!
    }
}
