import AppKit
import CoreText
import simd

/// The laptop as triangles, in centimeters: a base with a real keyboard, and a lid that turns on its hinge.
struct Mesh {
    var pos: [V3] = [], nrm: [V3] = [], mat: [UInt8] = []
    mutating func tri(_ a: V3, _ b: V3, _ c: V3, _ na: V3, _ nb: V3, _ nc: V3, _ m: UInt8) { pos += [a, b, c]; nrm += [na, nb, nc]; mat.append(m) }
    mutating func quad(_ p: [V3], _ n: [V3], _ m: UInt8) { tri(p[0], p[1], p[2], n[0], n[1], n[2], m); tri(p[0], p[2], p[3], n[0], n[2], n[3], m) }
    static func outline(_ w: Float, _ d: Float, _ r: Float, _ n: Int) -> [(SIMD2<Float>, SIMD2<Float>)] {
        let r = max(0.001, r); return (0..<4).flatMap { c in (0...n).map { i in
            let a = (Float(c) + Float(i) / Float(n)) * .pi / 2, k = SIMD2(cos(a), sin(a)), s: SIMD2<Float> = [[1, 1], [-1, 1], [-1, -1], [1, -1]][c]
            return (s * SIMD2(w / 2 - r, d / 2 - r) + k * r, k) } }
    }
    /// A slab with rounded corners and softened edges. `hole` leaves a rounded opening in its top.
    mutating func slab(_ w: Float, _ d: Float, _ y0: Float, _ y1: Float, r: Float, top: Float, bottom: Float, at c: SIMD2<Float> = .zero, _ m: UInt8, cap: UInt8? = nil, under: UInt8? = nil, n: Int = 14, steps: Int = 6, hole: (w: Float, d: Float, r: Float, at: SIMD2<Float>, depth: Float)? = nil) {
        var rings: [(Float, Float, SIMD2<Float>)] = []  // inset, height, (outward, upward) of the normal
        for k in 0...steps { let a = Float(k) / Float(steps) * .pi / 2; rings.append((bottom * (1 - sin(a)), y0 + bottom * (1 - cos(a)), [sin(a), -cos(a)])) }
        for k in 0...steps { let a = Float(k) / Float(steps) * .pi / 2; rings.append((top * (1 - cos(a)), y1 - top * (1 - sin(a)), [cos(a), sin(a)])) }
        let loops = rings.map { ring in Mesh.outline(w - 2 * ring.0, d - 2 * ring.0, r - ring.0, n).map { (V3($0.0.x + c.x, ring.1, $0.0.y + c.y), V3($0.1.x * ring.2.x, ring.2.y, $0.1.y * ring.2.x)) } }
        let count = loops[0].count
        for k in 1..<loops.count { for i in 0..<count { let j = (i + 1) % count, a = loops[k - 1], b = loops[k]; quad([a[i].0, a[j].0, b[j].0, b[i].0], [a[i].1, a[j].1, b[j].1, b[i].1], m) } }
        let up = V3(0, 1, 0), first = loops[0], last = loops.last!
        for i in 0..<count { let j = (i + 1) % count; tri(V3(c.x, y0, c.y), first[i].0, first[j].0, -up, -up, -up, under ?? m)
            guard let hole else { tri(V3(c.x, y1, c.y), last[i].0, last[j].0, up, up, up, cap ?? m); continue }
            let h = Mesh.outline(hole.w, hole.d, hole.r, n).map { V3($0.0.x + hole.at.x, y1, $0.0.y + hole.at.y) }, inward = Mesh.outline(hole.w, hole.d, hole.r, n).map { V3(-$0.1.x, 0, -$0.1.y) }, drop = V3(0, -hole.depth, 0)
            quad([last[i].0, last[j].0, h[j], h[i]], [up, up, up, up], cap ?? m); quad([h[i], h[j], h[j] + drop, h[i] + drop], [inward[i], inward[j], inward[j], inward[i]], m)
            tri(V3(hole.at.x, y1 - hole.depth, hole.at.y), h[i] + drop, h[j] + drop, up, up, up, 2)
        }
    }
}

enum Laptop {
    static let w: Float = 31.3, d: Float = 21.6, top: Float = 1.06, gap: Float = 0.1, hinge = V3(0, 1.06 + 0.1, -10.8 + 0.3), k: Float = 30.2 / 1512, z0: Float = 1.05
    /// A US MacBook keyboard: full-height function keys and arrows in an upside-down T. Widths are in keys; each row is 14.5.
    static let rows: [[(String, Float)]] = [
        [("esc", 1.5)] + (1...12).map { ("F\($0)", 1) } + [("", 1)],
        ["~ `", "! 1", "@ 2", "# 3", "$ 4", "% 5", "^ 6", "& 7", "* 8", "( 9", ") 0", "_ -", "+ ="].map { ($0, 1) } + [("delete", 1.5)],
        [("tab", 1.5)] + ["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P", "{ [", "} ]", "| \\"].map { ($0, 1) },
        [("caps lock", 1.75)] + ["A", "S", "D", "F", "G", "H", "J", "K", "L", ": ;", "\" '"].map { ($0, 1) } + [("return", 1.75)],
        [("shift", 2.25)] + ["Z", "X", "C", "V", "B", "N", "M", "< ,", "> .", "? /"].map { ($0, 1) } + [("shift", 2.25)],
        [("fn", 1), ("control", 1), ("option", 1), ("command", 1.25), ("", 5), ("command", 1.25), ("option", 1), ("left", 1), ("up", 1), ("right", 1)],
    ]
    struct Key { let x, z, w, d: Float, name: String }
    static let keys: [Key] = rows.enumerated().flatMap { i, row -> [Key] in
        let pitch: Float = 1.89, gap: Float = 0.3, deep: Float = 1.56, z = -7.92 + Float(i) * 1.86, half: Float = 0.76, low = z + (deep - half) / 2; var x = -(14.5 * pitch - gap) / 2
        return row.flatMap { name, units -> [Key] in
            let w = units * pitch - gap, c = x + w / 2; x += w + gap
            switch name {
            case "left", "right": return [Key(x: c, z: low, w: w, d: half, name: name)]
            case "up": return [Key(x: c, z: z - (deep - half) / 2, w: w, d: half, name: "up"), Key(x: c, z: low, w: w, d: half, name: "down")]
            default: return [Key(x: c, z: z, w: w, d: deep, name: name)]
            }
        }
    }
    /// What's printed on a key: words and symbols, each at a spot from the key's middle, in centimeters.
    private static func print(_ k: Key, _ c: CGContext, _ at: CGPoint) {
        let red = CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1), w = CGFloat(k.w) / 2 - 0.2
        let text = { (s: String, size: CGFloat, x: CGFloat, y: CGFloat, side: CGFloat) in
            let l = line(s, CTFontCreateWithFontDescriptor(NSFont.systemFont(ofSize: 10, weight: .regular).fontDescriptor, size, nil), red); c.textPosition = CGPoint(x: at.x + x - width(l) * (side + 1) / 2, y: at.y + y - size * 0.35); CTLineDraw(l, c) }
        let glyph = { (name: String, size: CGFloat, x: CGFloat, y: CGFloat, side: CGFloat) in
            let (i, s) = symbol(name, 20, .regular), z = CGSize(width: s.width * size / 20, height: s.height * size / 20); c.saveGState(); let r = CGRect(x: at.x + x - z.width * (side + 1) / 2, y: at.y + y - z.height / 2, width: z.width, height: z.height); c.clip(to: r, mask: i.alpha); c.setFillColor(red); c.fill(r); c.restoreGState() }
        let media = ["sun.min", "sun.max", "rectangle.3.group", "magnifyingglass", "mic", "moon", "backward", "playpause", "forward", "speaker", "speaker.wave.1", "speaker.wave.3"]
        switch k.name {
        case "": break
        case "left", "right", "up", "down": glyph("arrowtriangle.\(k.name).fill", 0.22, 0, 0, 0)
        case "esc", "tab", "caps lock": text(k.name, 0.28, -w, -0.46, -1)
        case "delete", "return": text(k.name, 0.28, w, -0.46, 1)
        case "shift": text("shift", 0.28, k.x > 0 ? w : -w, -0.46, k.x > 0 ? 1 : -1)
        case "fn": text("fn", 0.28, w, 0.44, 1); glyph("globe", 0.3, -w, -0.44, -1)
        case "control", "option", "command": let side: CGFloat = k.x > 0 ? -1 : 1; glyph(k.name, 0.3, side * w, 0.44, side); text(k.name, 0.26, 0, -0.46, 0)
        case let f where f.hasPrefix("F") && f.count > 1: glyph(media[Int(f.dropFirst())! - 1], 0.36, 0, 0.14, 0); text(f, 0.2, 0, -0.46, 0)
        case let pair where pair.contains(" "): let s = pair.split(separator: " ").map(String.init); text(s[0], 0.4, 0, 0.3, 0); text(s[1], 0.4, 0, -0.3, 0)
        default: text(k.name, 0.48, 0, 0, 0)
        }
    }

    /// The parts that stay put, then the lid, hinge at the origin and lying flat over the keys.
    static func build() -> [Mesh] {
        var base = Mesh(), lid = Mesh(), desk = Mesh(); let well = (w: Float(27.5), d: Float(11.24), r: Float(0.34), at: SIMD2<Float>(0, -3.27), depth: Float(0.16))
        base.slab(w, d, 0.14, top, r: 1.25, top: 0.07, bottom: 0.36, 0, cap: 5, under: 7, n: 20, steps: 8, hole: well)
        for k in keys { base.slab(k.w, k.d, top - 0.15, top - 0.004, r: 0.17, top: 0.035, bottom: 0.01, at: [k.x, k.z], 1, n: 5, steps: 3) }
        for x in [Float(-12.6), 12.6] { for z in [Float(-8), 8] { base.slab(1.5, 1.5, 0, 0.2, r: 0.75, top: 0.02, bottom: 0.05, at: [x, z], 7) } }
        // Ports: a hair proud of the side, too thin to see as anything but openings.
        for side in [Float(-1), 1] { for z in side < 0 ? [Float(-7.4), -5.6] : [Float(-7.2)] { port(&base, V3(side * (w / 2 + 0.002), 0.62, z), side) } }
        base.slab(26.6, 0.62, top - 0.24, top + 0.06, r: 0.1, top: 0.1, bottom: 0.1, at: [0, -d / 2 + 0.42], 7)
        lid.slab(w, d, -0.01, 0.42, r: 1.25, top: 0.13, bottom: 0.05, at: [0, d / 2 - 0.3], 0, under: 6, n: 20, steps: 8)
        let glass = Mesh.outline(w - 0.22, d - 0.22, 1.14, 20), y: Float = -0.022, c = V3(0, y, d / 2 - 0.3), down = V3(0, -1, 0)
        for i in 0..<glass.count { let a = glass[i].0, b = glass[(i + 1) % glass.count].0; lid.tri(c, c + V3(a.x, 0, a.y), c + V3(b.x, 0, b.y), down, down, down, 3) }
        let f: Float = 500, up = V3(0, 1, 0); desk.quad([V3(-f, 0, -f), V3(f, 0, -f), V3(f, 0, f), V3(-f, 0, f)], [up, up, up, up], 4)
        return [base, lid, desk]
    }
    private static func port(_ m: inout Mesh, _ c: V3, _ side: Float) {
        let o = Mesh.outline(0.86, 0.28, 0.139, 8), n = V3(side, 0, 0); for i in 0..<o.count { let a = o[i].0, b = o[(i + 1) % o.count].0; m.tri(c, c + V3(0, a.y, a.x), c + V3(0, b.y, b.x), n, n, n, 6) }
    }
    static func lidMatrix(_ open: Double) -> simd_float4x4 { var m = simd_float4x4(simd_quatf(angle: Float(-open * .pi / 180), axis: [1, 0, 0])); m.columns.3 = SIMD4(hinge, 1); return m }
    /// A point on the display, in the app's own points with the panel at the center, out in the room.
    static func world(_ x: Double, _ y: Double, open: Double) -> V3 { let p = lidMatrix(open) * SIMD4(Float(x + 518) * k, -0.022, z0 + Float(y + 692) * k, 1); return V3(p.x, p.y, p.z) }

    /// Red: key legends. Green: speaker holes and the trackpad's groove. Blue: the trackpad.
    static let deck: CGImage = canvas(CGFloat(w), CGFloat(d), 130.8) { c in
        c.setFillColor(gray(0)); c.fill(CGRect(x: 0, y: 0, width: 32, height: 22)); let put = { (x: Float, z: Float) in CGPoint(x: CGFloat(x + w / 2), y: CGFloat(d / 2 - z)) }
        let pad = CGRect(x: CGFloat(w) / 2 - 6.5, y: CGFloat(d) / 2 - 10.35, width: 13, height: 7.7); c.addPath(round(pad, 0.42)); c.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)); c.fillPath(); c.addPath(round(pad, 0.42)); c.setStrokeColor(CGColor(srgbRed: 0, green: 0.9, blue: 0, alpha: 1)); c.setLineWidth(0.035); c.strokePath()
        c.setFillColor(CGColor(srgbRed: 0, green: 1, blue: 0, alpha: 1))
        for side in [Float(-1), 1] { for i in 0..<7 { for j in 0..<72 { let p = put(side * (14.02 + Float(i) * 0.15), -8.65 + Float(j) * 0.15 + (i % 2 == 0 ? 0 : 0.075)); c.fillEllipse(in: CGRect(x: p.x - 0.036, y: p.y - 0.036, width: 0.072, height: 0.072)) } } }
        for k in keys { print(k, c, put(k.x, k.z)) }
    }
}
