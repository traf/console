import Foundation

// What both videos' sounds are made of. Each has its own score, which says how long it is.
let rate = 48_000.0, n = Int(rate * length)
var L = [Float](repeating: 0, count: n), R = L, wetL = L, wetR = L
var seed: UInt64 = 42
func noise() -> Double { seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return Double(Int64(bitPattern: seed) >> 11) / Double(1 << 52) }
func add(_ at: Double, _ dur: Double, pan: Double = 0, wet: Double = 0, _ f: (Double) -> Double) {
    let s = Int(at * rate), gl = cos((pan + 1) * .pi / 4), gr = sin((pan + 1) * .pi / 4)
    for i in 0..<Int(dur * rate) where s + i < n && s + i >= 0 {
        let v = f(Double(i) / rate); L[s + i] += Float(v * gl); R[s + i] += Float(v * gr); wetL[s + i] += Float(v * wet * gl); wetR[s + i] += Float(v * wet * gr)
    }
}
let tau = 2 * Double.pi
/// A ringing body: what a knock sounds like through metal or plastic.
func knock(_ t: Double, _ g: Double, _ modes: [(Double, Double, Double)], pan: Double = 0, wet: Double = 0.12) { for (f, decay, a) in modes { add(t, min(1.2, 7 / decay), pan: pan, wet: wet) { x in g * a * min(1, x * 3000) * exp(-x * decay) * sin(tau * f * x) } } }
/// Air: noise between two edges, shaped over its length.
func air(_ t: Double, _ d: Double, _ g: Double, low: Double, high: Double, pan: Double = 0, wet: Double = 0.2, _ shape: @escaping (Double) -> Double) {
    var a = 0.0, b = 0.0, c = 0.0; let kh = 1 - exp(-tau * high / rate), kl = 1 - exp(-tau * low / rate)
    add(t, d, pan: pan, wet: wet) { x in a += kh * (noise() - a); b += kh * (a - b); c += kl * (b - c); return g * (b - c) * shape(x / d) }
}
/// A trackpad press: a dull tap down, a lighter one back up.
func click(_ t: Double, _ g: Double = 1) {
    for (at, k) in [(0.0, 1.0), (0.074, 0.42)] { knock(t + at, 0.11 * g * k, [(186, 90, 1), (420, 150, 0.5), (1240, 420, 0.22)], wet: 0.06); air(t + at, 0.007, 0.5 * g * k, low: 900, high: 5200, wet: 0.05) { 1 - $0 } }
}
/// Something on the display changing: felt more than heard.
func shift(_ t: Double, _ g: Double = 1) { add(t, 0.5, wet: 0.3) { x in 0.085 * g * min(1, x * 160) * exp(-x * 9) * sin(tau * (62 * x + 1.1 * (1 - exp(-x * 26)))) } }
func pass(_ from: Double, _ to: Double, _ g: Double, pan: Double = 0) { air(from, to - from, g, low: 90, high: 620, pan: pan, wet: 0.35) { x in pow(sin(x * .pi), 2.2) } }

// A small room, then a soft limit.
func room(_ x: [Float], _ offset: Int) -> [Float] {
    var out = [Float](repeating: 0, count: n)
    for d in [1557, 1617, 1491, 1422, 1277, 1356] { var b = [Float](repeating: 0, count: d + offset), i = 0, lp: Float = 0
        for k in 0..<n { let y = b[i]; lp = y * 0.72 + lp * 0.28; b[i] = x[k] + lp * 0.84; out[k] += y / 6; i = (i + 1) % b.count } }
    for d in [225, 556] { var b = [Float](repeating: 0, count: d + offset), i = 0; for k in 0..<n { let y = b[i], v = out[k] + y * 0.5; b[i] = v; out[k] = y - v * 0.5; i = (i + 1) % b.count } }
    return out
}
/// Mixes everything added so far into a file.
func write(_ path: String) {
    let rl = room(wetL, 0), rr = room(wetR, 23); var pcm = [Int16](); pcm.reserveCapacity(n * 2); var peak: Float = 0
    for i in 0..<n {
        let fade = Float(min(1, max(0, (length - 0.03 - Double(i) / rate) / 0.5)))
        for v in [L[i] + rl[i] * 0.9, R[i] + rr[i] * 0.9] { let y = tanh(v * 1.25) * 0.84 * fade; peak = max(peak, abs(y)); pcm.append(Int16(y * 32767)) }
    }
    var d = Data(); func u32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { d.append(contentsOf: $0) } }; func u16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { d.append(contentsOf: $0) } }
    let bytes = pcm.count * 2
    d.append("RIFF".data(using: .ascii)!); u32(36 + bytes); d.append("WAVEfmt ".data(using: .ascii)!); u32(16); u16(1); u16(2); u32(48000); u32(192000); u16(4); u16(16); d.append("data".data(using: .ascii)!); u32(bytes); pcm.withUnsafeBytes { d.append(contentsOf: $0) }
    try! d.write(to: URL(filePath: path)); print("sound peak", peak)
}
