import AppKit
import CoreText
import SceneKit
import simd

/// The project folder, where the build is run from.
let home = URL(filePath: FileManager.default.currentDirectoryPath)
let W: CGFloat = 1920, H: CGFloat = 1080
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
typealias V3 = SIMD3<Float>

// MARK: Time
func p(_ t: Double, _ a: Double, _ b: Double) -> Double { min(1, max(0, (t - a) / (b - a))) }
func outExpo(_ x: Double) -> Double { x >= 1 ? 1 : 1 - pow(2, -10 * x) }
func outCubic(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
func inCubic(_ x: Double) -> Double { x * x * x }
func inOut(_ x: Double) -> Double { x < 0.5 ? 16 * pow(x, 5) : 1 - pow(-2 * x + 2, 5) / 2 }
func smooth(_ x: Double) -> Double { x * x * (3 - 2 * x) }
/// Leaves briskly, arrives gently, and never jerks: moves can overlap without a seam.
func glide(_ x: Double) -> Double { let q = 1 - pow(1 - x, 1.5); return q * q * q * (q * (6 * q - 15) + 10) }
func mix(_ a: Double, _ b: Double, _ x: Double) -> Double { a + (b - a) * x }
/// SwiftUI's spring, as the app uses it.
func spring(_ t: Double, _ response: Double = 0.28, _ damping: Double = 0.8) -> Double {
    guard t > 0 else { return 0 }
    let w = 2 * Double.pi / response, d = w * sqrt(1 - damping * damping)
    return 1 - exp(-damping * w * t) * (cos(d * t) + damping * w / d * sin(d * t))
}

// MARK: Drawing
func load(_ name: String) -> CGImage {
    let s = CGImageSourceCreateWithURL(home.appending(path: "art/" + name + ".png") as CFURL, nil)!
    return CGImageSourceCreateImageAtIndex(s, 0, nil)!
}
func canvas(_ w: CGFloat, _ h: CGFloat, _ scale: CGFloat, _ draw: (CGContext) -> Void) -> CGImage {
    let c = CGContext(data: nil, width: Int(w * scale), height: Int(h * scale), bitsPerComponent: 8, bytesPerRow: 0, space: rgb,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x: scale, y: scale); c.interpolationQuality = .high; draw(c); return c.makeImage()!
}
/// The app blends its glass the way screens do; the renderer blends as light does, which would wash it out. This
/// adjusts each pixel's opacity so that over the dark panel it lands on the app's own color.
func forLight(_ i: CGImage) -> CGImage {
    let w = i.width, h = i.height, c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!; c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h))
    let px = c.data!.bindMemory(to: UInt8.self, capacity: w * h * 4), lin = { (v: Float) -> Float in v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }, under: Float = 0.028, floor = lin(under)
    var table = [UInt8](repeating: 0, count: 65536)
    for a in 1..<256 { for v in 0..<256 { let o = Float(a) / 255, s = Float(v) / 255, d = lin(s) - floor; table[a << 8 | v] = UInt8(min(255, max(0, (d < 0.02 ? o : (lin(under + (s - under) * o) - floor) / d) * 255 + 0.5))) } }
    for k in 0..<w * h { let q = px + k * 4, a = Int(q[3]); if a == 0 || a == 255 { continue }; let top = Int(max(q[0], q[1], q[2])), b = Int(table[a << 8 | min(255, top * 255 / a)]); for j in 0..<3 { q[j] = UInt8(min(b, Int(q[j]) * b / a)) }; q[3] = UInt8(b) }
    return c.makeImage()!
}
extension CGImage {
    /// Its alpha as a mask.
    var alpha: CGImage {
        let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
        c.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height)); return c.makeImage()!
    }
}
func gray(_ v: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: v, green: v, blue: v, alpha: a) }
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a) }
func round(_ r: CGRect, _ k: CGFloat) -> CGPath { CGPath(roundedRect: r, cornerWidth: k, cornerHeight: k, transform: nil) }

func geist(_ size: CGFloat, _ weight: Int = 500, mono: Bool = false) -> CTFont {
    let d = CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: mono ? "Geist Mono" : "Geist", kCTFontVariationAttribute: [0x7767_6874: weight]] as CFDictionary)
    return CTFontCreateWithFontDescriptor(d, size, nil)
}
func line(_ s: String, _ font: CTFont, _ c: CGColor, _ tracking: CGFloat = 0) -> CTLine {
    CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [
        .init(kCTFontAttributeName as String): font, .init(kCTForegroundColorAttributeName as String): c, .init(kCTKernAttributeName as String): tracking]))
}
func width(_ l: CTLine) -> CGFloat { CGFloat(CTLineGetTypographicBounds(l, nil, nil, nil)) }
func symbol(_ name: String, _ size: CGFloat, _ weight: NSFont.Weight = .medium, _ white: CGFloat = 0.92) -> (CGImage, CGSize) {
    let i = NSImage(systemSymbolName: name, accessibilityDescription: nil)!.withSymbolConfiguration(.init(pointSize: size, weight: weight))!
    let s = i.size
    return (canvas(s.width, s.height, 16) { c in
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        i.draw(in: NSRect(origin: .zero, size: s)); NSGraphicsContext.restoreGraphicsState()
        c.setBlendMode(.sourceAtop); c.setFillColor(gray(white)); c.fill(CGRect(origin: .zero, size: s))
    }, s)
}

// MARK: Scene
/// A flat image in the world, lit by nothing, 1 unit to a point. Later ones draw over earlier ones.
var layer = 0
func plane(_ image: CGImage?, _ w: CGFloat, _ h: CGFloat, _ x: CGFloat = 0, _ y: CGFloat = 0, _ z: CGFloat = 0) -> SCNNode {
    let g = SCNPlane(width: w, height: h), m = g.firstMaterial!
    m.lightingModel = .constant; m.diffuse.contents = image; m.diffuse.mipFilter = .linear; m.diffuse.maxAnisotropy = 16
    m.isDoubleSided = true; m.writesToDepthBuffer = false; m.readsFromDepthBuffer = false
    let n = SCNNode(geometry: g); n.position = SCNVector3(x, y, z); layer += 1; n.renderingOrder = layer
    return n
}
extension SCNNode {
    func set(_ image: CGImage) { geometry!.firstMaterial!.diffuse.contents = image }
    func size(_ s: Double) { scale = SCNVector3(s, s, s) }
}

struct Cam {
    var x = 0.0, y = 0.0, z = 0.0, dist = 1000.0, yaw = 0.0, pitch = 0.0, roll = 0.0
    static let fov = 28.0
    func to(_ b: Cam, _ k: Double) -> Cam {
        // The aim follows the distance, so what a zoom is heading for never leaves the frame.
        let d = exp(mix(log(dist), log(b.dist), k)), a = abs(b.dist / dist - 1) > 0.001 ? (d - dist) / (b.dist - dist) : k
        return Cam(x: mix(x, b.x, a), y: mix(y, b.y, a), z: mix(z, b.z, a), dist: d, yaw: mix(yaw, b.yaw, k), pitch: mix(pitch, b.pitch, k), roll: mix(roll, b.roll, k))
    }
    var rotation: simd_quatf {
        let r = { (d: Double) in Float(d * .pi / 180) }
        return simd_quatf(angle: r(yaw), axis: [0, 1, 0]) * simd_quatf(angle: r(pitch), axis: [1, 0, 0]) * simd_quatf(angle: r(roll), axis: [0, 0, 1])
    }
    var position: V3 { V3(Float(x), Float(y), Float(z)) + rotation.act([0, 0, Float(dist)]) }
    func apply(_ n: SCNNode) { n.simdOrientation = rotation; n.simdPosition = position }
    /// Where a point in the world lands on the frame, from the bottom left.
    func project(_ q: V3) -> CGPoint {
        let c = rotation.inverse.act(q - position), f = Float(H / 2) / tan(Float(Cam.fov) * .pi / 360)
        return CGPoint(x: W / 2 + CGFloat(c.x / -c.z * f), y: H / 2 + CGFloat(c.y / -c.z * f))
    }
}
