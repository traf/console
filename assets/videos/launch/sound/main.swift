import Foundation

// The launch video's score, in time with src/film.swift: 120 beats a minute, one beat is 0.5s.
let length = 24.5

/// The bed: a low held fifth that drifts, heard through a filter. The lid closes the filter, and opens it again.
func open(_ t: Double) -> Double {
    if t < 2.5 { return 110 + 72 * t }; if t < 7.7 { return 290 + 52 * (t - 2.5) }; if t < 8.5 { let k = (t - 7.7) / 0.8; return 560 * pow(0.13, k * k) }; if t < 10.3 { return 73 }
    if t < 11.6 { let k = (t - 10.3) / 1.3; return 73 * pow(7, k * k * (3 - 2 * k)) }; if t < 21.25 { return 511 + 18 * (t - 11.6) }; return max(60, 685 - (t - 21.25) * 350)
}
for side in [-1.0, 1.0] {
    var a = 0.0, b = 0.0, c = 0.0, ph = [0.0, 0.3, 0.7, 0.1]
    let notes: (Double) -> [Double] = { t in t < 6.5 ? [55, 82.41, 110, 164.81] : t < 11.5 ? [43.65, 87.31, 130.81, 164.81] : t < 15.5 ? [55, 82.41, 123.47, 164.81] : t >= 17.5 && t < 19.5 ? [43.65, 87.31, 130.81, 164.81] : [55, 82.41, 110, 164.81] }
    add(0, length, pan: side * 0.8, wet: 0.25) { t in
        var s = 0.0; for (i, f) in notes(t).enumerated() { ph[i] += (f * (1 + side * 0.0011 * Double(i + 1)) + 0.05 * sin(tau * 0.11 * t + Double(i))) / rate; ph[i] -= floor(ph[i]); s += (2 * ph[i] - 1) * [0.5, 0.36, 0.22, 0.13][i] }
        let k = 1 - exp(-tau * open(t) / rate); a += k * (s - a); b += k * (a - b); c += k * (b - c); return 0.23 * c * min(1, t / 1.4)
    }
}
/// The pulse: muted, dry, off for the lid.
for i in 20..<170 {
    let t = Double(i) * 0.125; if t >= 7.7 && t < 11.5 { continue }; let step = (i - 20) % 16, root = t < 6.5 || (t >= 11.5 && t < 17.5) || t >= 19.5 ? 55.0 : 43.65, hit = [0, 3, 6, 8, 11, 14].contains(step)
    if hit { let f = step == 11 ? root * 1.5 : root; add(t, 0.22) { x in let e = min(1, x * 260) * exp(-x * 17); return 0.13 * e * (sin(tau * f * x) + 0.5 * sin(tau * 2 * f * x) * exp(-x * 30) + 0.16 * sin(tau * 5 * f * x) * exp(-x * 90)) } }
    if step % 8 == 0 { add(t, 0.3) { x in 0.24 * exp(-x * 15) * sin(tau * (44 * x + 1.5 * (1 - exp(-x * 60)))) } }
    if step % 4 == 2 { air(t, 0.026, 0.1, low: 5200, high: 11000, pan: step % 8 == 2 ? -0.35 : 0.35, wet: 0.1) { pow(1 - $0, 3) } }
}
air(0, length, 0.012, low: 120, high: 900, wet: 0) { _ in 1 }  // the room itself

click(2.5); shift(2.52, 1.1); pass(2.4, 3.7, 0.15, pan: 0.2); pass(3.3, 4.6, 0.1, pan: -0.2)
click(4.5); shift(4.52); pass(4.9, 6.4, 0.1, pan: 0.1)
for i in 0..<30 { let k = Double(i) / 29; air(5.02 + k * 1.06, 0.006, 0.12 * sin(k * .pi) + 0.03, low: 2600, high: 7000, pan: 0.3, wet: 0.08) { 1 - $0 } }  // minutes going by
click(6.5); shift(6.52); pass(6.6, 7.9, 0.2)
// The lid: air pressed out, then metal meeting metal through a rubber lip.
air(7.75, 0.75, 0.2, low: 140, high: 1100, wet: 0.2) { x in pow(x, 3) * (1 - pow(x, 24)) }
knock(8.495, 0.5, [(58, 13, 1), (97, 19, 0.55), (171, 34, 0.3), (318, 60, 0.13), (742, 130, 0.05)], wet: 0.28); air(8.49, 0.03, 0.5, low: 300, high: 2400, wet: 0.2) { pow(1 - $0, 2) }
add(8.65, 1.75, wet: 0.2) { x in 0.05 * sin(min(1, x / 1.75) * .pi) * sin(tau * 55 * x) * (0.8 + 0.2 * cos(tau * x)) }
// Open again: the lip lets go, and air rushes in on the way to the menu bar.
knock(10.32, 0.14, [(132, 60, 1), (290, 110, 0.4)], wet: 0.2); air(10.3, 0.9, 0.12, low: 160, high: 1300, wet: 0.25) { x in min(1, x * 8) * pow(1 - x, 1.4) }; pass(10.6, 12.2, 0.2)
pass(12.3, 13.4, 0.1, pan: 0.2); click(13.5); shift(13.67, 1.2); air(13.66, 0.3, 0.1, low: 200, high: 1500, pan: -0.1, wet: 0.3) { x in pow(1 - x, 1.6) * min(1, x * 6) }
pass(14.8, 16, 0.13, pan: -0.2); click(16); shift(16.04); air(16.05, 0.55, 0.1, low: 260, high: 2000, pan: -0.4, wet: 0.35) { x in pow(1 - x, 2) * min(1, x * 5) }
// Down the list: ticks of a scroll, then something heavy leaving, twice.
for from in [16.95, 18.9] { for i in 0..<9 { let k = Double(i) / 8; air(from + 0.7 * (0.5 - 0.5 * cos(k * .pi)), 0.005, 0.05 + 0.05 * sin(k * .pi), low: 1800, high: 5200, pan: 0.15, wet: 0.06) { 1 - $0 } } }
pass(16.6, 17.8, 0.12, pan: 0.2); click(18); shift(18.46, 1.2); air(18.45, 0.4, 0.09, low: 160, high: 1200, pan: 0.2, wet: 0.35) { x in pow(1 - x, 1.8) * min(1, x * 6) }
pass(18.7, 19.9, 0.12, pan: -0.1); click(20); shift(20.46, 1.2); air(20.45, 0.6, 0.12, low: 240, high: 2200, pan: 0.2, wet: 0.4) { x in pow(1 - x, 2) * min(1, x * 5) }
pass(21.1, 22.45, 0.2); add(22.4, 1.8, wet: 0.4) { x in 0.2 * min(1, x * 60) * exp(-x * 3) * sin(tau * (41.2 * x + 0.8 * (1 - exp(-x * 20)))) }

write(CommandLine.arguments[1])
