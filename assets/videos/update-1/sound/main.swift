import Foundation

// The score, in time with src/film.swift: 120 beats a minute, one beat is 0.5s. The launch video's sounds and key.
let length = 27.5

/// The bed: a low held fifth that drifts, heard through a filter that opens with the light.
func open(_ t: Double) -> Double {
    if t < 2 { return 110 + 90 * t }; if t < 7.5 { return 290 + 44 * (t - 2) }; if t < 9.25 { return 532 + 900 * (1 - exp(-(t - 7.5) * 5)) }
    if t < 9.75 { return 1432 - 1900 * (t - 9.25) }; if t < 24.75 { return 482 + 14 * (t - 9.75) }; return max(60, 692 - (t - 24.75) * 350)
}
for side in [-1.0, 1.0] {
    var a = 0.0, b = 0.0, c = 0.0, ph = [0.0, 0.3, 0.7, 0.1]
    let notes: (Double) -> [Double] = { t in (7.5..<11.25).contains(t) || (18.75..<20.75).contains(t) ? [43.65, 87.31, 130.81, 164.81] : (14.75..<18.75).contains(t) ? [55, 82.41, 123.47, 164.81] : [55, 82.41, 110, 164.81] }
    add(0, length, pan: side * 0.8, wet: 0.25) { t in
        var s = 0.0; for (i, f) in notes(t).enumerated() { ph[i] += (f * (1 + side * 0.0011 * Double(i + 1)) + 0.05 * sin(tau * 0.11 * t + Double(i))) / rate; ph[i] -= floor(ph[i]); s += (2 * ph[i] - 1) * [0.5, 0.36, 0.22, 0.13][i] }
        let k = 1 - exp(-tau * open(t) / rate); a += k * (s - a); b += k * (a - b); c += k * (b - c); return 0.23 * c * min(1, t / 1.4)
    }
}
/// The pulse: muted, dry, off while the light is on.
for i in 16..<198 {
    let t = Double(i) * 0.125; if t >= 7.5 && t < 9.25 { continue }; let step = (i - 16) % 16, root = (9.25..<11.25).contains(t) || (18.75..<20.75).contains(t) ? 43.65 : 55.0, hit = [0, 3, 6, 8, 11, 14].contains(step)
    if hit { let f = step == 11 ? root * 1.5 : root; add(t, 0.22) { x in let e = min(1, x * 260) * exp(-x * 17); return 0.13 * e * (sin(tau * f * x) + 0.5 * sin(tau * 2 * f * x) * exp(-x * 30) + 0.16 * sin(tau * 5 * f * x) * exp(-x * 90)) } }
    if step % 8 == 0 { add(t, 0.3) { x in 0.24 * exp(-x * 15) * sin(tau * (44 * x + 1.5 * (1 - exp(-x * 60)))) } }
    if step % 4 == 2 { air(t, 0.026, 0.1, low: 5200, high: 11000, pan: step % 8 == 2 ? -0.35 : 0.35, wet: 0.1) { pow(1 - $0, 3) } }
}
air(0, length, 0.012, low: 120, high: 900, wet: 0) { _ in 1 }  // the room itself

/// Something leaving, or opening out.
func whoosh(_ t: Double, _ d: Double, _ g: Double, pan: Double = 0) { air(t, d, g, low: 200, high: 1700, pan: pan, wet: 0.35) { x in pow(1 - x, 1.8) * min(1, x * 6) } }
func ticks(_ from: Double, _ d: Double, _ n: Int) { for i in 0..<n { let k = Double(i) / Double(n - 1); air(from + d * (0.5 - 0.5 * cos(k * .pi)), 0.005, 0.05 + 0.05 * sin(k * .pi), low: 1800, high: 5200, pan: 0.15, wet: 0.06) { 1 - $0 } } }

shift(2.02, 1.1); pass(1.9, 3.5, 0.15, pan: 0.2)
click(4); shift(4.04, 1.1); whoosh(4.02, 0.4, 0.12, pan: 0.1); pass(4.1, 5.4, 0.1); click(6); whoosh(6.02, 0.3, 0.08)
// The light: a hum that fills the room, then none.
click(7.5); shift(7.56, 1.4); pass(7.2, 8.8, 0.2); add(7.56, 1.7, wet: 0.4) { x in 0.05 * min(1, x * 30) * min(1, (1.69 - x) * 40) * (sin(tau * 110 * x) + 0.6 * sin(tau * 164.81 * x) + 0.4 * sin(tau * 220 * x)) }
knock(9.25, 0.16, [(132, 60, 1), (290, 110, 0.4)], wet: 0.25); pass(9.3, 11, 0.16); ticks(9.8, 0.9, 7)
click(11.25); shift(11.29); whoosh(11.55, 0.25, 0.06); pass(11.4, 12.6, 0.12, pan: -0.3); whoosh(12.3, 0.5, 0.1, pan: -0.5)
shift(13.27, 0.9); pass(12.8, 14.1, 0.12, pan: 0.2); click(14.75); shift(14.8); whoosh(14.8, 0.4, 0.12, pan: -0.3); pass(14.9, 16, 0.08)
click(16.75); whoosh(16.78, 0.3, 0.07, pan: -0.3); shift(17.2, 1.2); whoosh(17.2, 0.4, 0.1, pan: 0.2); pass(17.3, 18.6, 0.12); ticks(17.6, 0.75, 11)
click(18.75, 0.8); whoosh(18.8, 0.8, 0.05); shift(19.2, 0.7); knock(19.7, 0.1, [(186, 70, 1), (420, 130, 0.4)], wet: 0.15); pass(20, 21.3, 0.1)
shift(20.77, 1.3); whoosh(20.75, 0.4, 0.09); shift(21.77, 1.3); whoosh(21.75, 0.4, 0.09); pass(21.8, 23, 0.1)
for (i, t) in [22.75, 23.25, 23.75].enumerated() { let f = [440, 493.88, 659.26][i]; add(t, 0.6, pan: Double(i - 1) * 0.3, wet: 0.4) { x in 0.03 * min(1, x * 400) * exp(-x * 9) * sin(tau * f * x) }; shift(t, 0.6) }
pass(24.6, 25.95, 0.2); add(25.9, 1.6, wet: 0.4) { x in 0.2 * min(1, x * 60) * exp(-x * 3) * sin(tau * (41.2 * x + 0.8 * (1 - exp(-x * 20)))) }

write(CommandLine.arguments[1])
