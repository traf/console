import AppKit
import SceneKit

/// What's new since 1.3 as a function of time, at 120 beats a minute. One laptop, one shot, no cuts.
final class Film {
    /// The parts it's filmed in, by frame, and how many rays each point gets: more where the room shows.
    static let shots: [(name: String, from: Int, to: Int, samples: Int)] = [("open", 0, 426, 2), ("light", 426, 606, 7), ("desk", 606, 1650, 2)]
    let desk = Desk(), logo = load("../../launch/art/logo")
    static let open = 2.0, mirror = 4.0, unmirror = 6.0, light = 7.5, dark = 9.25, menus = 11.25, shut = 11.55, reopen = 13.25, peek = 14.75, kill = 16.75, killed = 17.2, grab = 18.75, drop = 19.7, mono = 20.75, dot = 21.75, colors = [22.75, 23.25, 23.75], away = 24.75

    // MARK: Camera
    /// Facing the display: centered on a point in the app's space, showing `width` points across.
    static func on(_ x: Double, _ y: Double, _ width: Double, _ yaw: Double = 0, _ pitch: Double = 0, _ roll: Double = 0) -> Cam {
        let p = Laptop.world(x, y, open: 108); return Cam(x: Double(p.x), y: Double(p.y), z: Double(p.z), dist: width * Double(Laptop.k) / 2 / (tan(Cam.fov * .pi / 360) * Double(W / H)), yaw: yaw, pitch: pitch - 18, roll: roll)
    }
    /// Each move starts before the last one lands, so the camera never stops.
    static let moves: [(from: Double, to: Double, Cam)] = [
        (0, 2.7, on(34, 270, 330, 20, 5)), (1.85, 3.6, on(-130, -10, 660, -12, 1)), (4.0, 5.5, on(-250, -14, 1120, 9, 1)), (6.0, 7.2, on(-110, -20, 760, -8, 1)),
        (7.2, 8.8, Cam(x: 0, y: 7.4, z: -1.5, dist: 74, yaw: 24, pitch: -13)), (9.3, 11.1, on(-140, -84, 700, -11, 1)), (11.3, 12.6, on(-985, 178, 640, 9, 1)), (12.7, 14.2, on(-150, -118, 720, -10, 1)),
        (14.75, 16.0, on(-270, -96, 1180, 6, 1)), (17.2, 18.6, on(-140, 34, 700, -11, 1)), (20.0, 21.4, on(-210, -8, 980, 8, 1)), (21.7, 23.2, on(-130, 40, 660, -9, 1)), (24.5, 26.0, on(0, 278, 173)),
    ]
    private func camera(_ t: Double) -> Cam {
        var c = Film.on(150, 277, 300, 34, 9, 2); for m in Film.moves { c = c.to(m.2, glide(p(t, m.from, m.to))) }
        c.yaw += 1.4 * sin(t * 0.6) * (1 - glide(p(t, 24.5, 26.0))); return c
    }

    // MARK: Action
    /// Sets the display for a moment and says how to film it.
    func pose(_ t: Double) -> Pose {
        let F = Film.self
        // The panel drops from its icon, as the app's does. Hiding app menus closes it, so they can be seen going.
        let shown = max(p(t, F.open, F.open + 0.1) * (1 - p(t, F.shut, F.shut + 0.12)), p(t, F.reopen, F.reopen + 0.1) * (1 - p(t, F.away, F.away + 0.12))), k = spring(t - (t < F.reopen ? F.open : F.reopen), 0.3, 0.86)
        desk.panel.isHidden = shown <= 0; desk.panel.opacity = shown; desk.panel.pivot = SCNMatrix4MakeTranslation(0, Desk.top, 0); desk.panel.position = SCNVector3(0, Desk.top, 0); desk.panel.size(mix(0.94, 1, k)); desk.capsule.opacity = shown
        let last = p(t, F.away - 0.1, F.away + 0.7); desk.icon.set(desk.icons[t > F.away + 0.3 ? 0 : 1]); desk.rest.opacity = 1 - last; desk.wall.opacity = 1 - last
        // Down to Interface, to the ports at the end, and back up.
        let down = t < F.shut + 0.2 ? 200 * glide(p(t, 9.7, 10.8)) : 557 * (1 - glide(p(t, 17.55, 18.4))), end = 557 - 52 * smooth(p(t, F.killed, F.killed + 0.3)); desk.scroll(min(down, end), end: end)

        // Sections, from the page's top. Tools goes above Power, which makes room once it's passed halfway.
        let held = p(t, F.grab, F.grab + 0.12) * (1 - smooth(p(t, F.drop, F.drop + 0.32))), up = glide(p(t, F.grab + 0.05, F.drop - 0.1)), passed = smooth(p(t, F.grab + 0.42, F.grab + 0.74)), y = { (n: Double) in Desk.top - CGFloat(n) }
        desk.power.node.position.y = y(mix(68, 217, passed)); desk.tools.node.position.y = y(mix(217, 68 - 5 * sin(up * .pi), up)); desk.interface.node.position.y = y(366); desk.activity.node.position.y = y(627)
        desk.tools.show([1, held]); for s in [desk.power, desk.interface, desk.activity] { s.node.opacity = 1 - 0.52 * held }
        let flip = spring(t - F.menus); desk.interface.show([1, min(1, max(0, flip))]); desk.green.opacity = min(1, max(0, flip)); desk.knob.position.x = CGFloat(134 + mix(-6, 6, flip))
        // A port, under the pointer, with its page up, on its way out, and gone.
        let over = p(t, F.peek - 0.4, F.peek - 0.32), up2 = p(t, F.peek, F.peek + 0.08), busy = p(t, F.kill, F.kill + 0.08), gone = smooth(p(t, F.killed, F.killed + 0.3)); desk.activity.show([gone < 1 ? 1 : 0, over * (gone < 1 ? 1 : 0), up2 * (gone < 1 ? 1 : 0), busy * (gone < 1 ? 1 : 0), gone])
        desk.spinner.opacity = busy * (1 - gone); desk.spinner.isHidden = desk.spinner.opacity <= 0; desk.spinner.eulerAngles.z = -(t * 10).rounded(.down) * .pi / 4
        let popped = spring(t - F.peek - 0.05, 0.32, 0.82), closing = p(t, F.kill + 0.03, F.kill + 0.2); desk.peek.opacity = p(t, F.peek + 0.05, F.peek + 0.17) * (1 - closing); desk.peek.isHidden = desk.peek.opacity <= 0; desk.peek.position = SCNVector3(-184, -128, 0); desk.peek.size(mix(0.86, 1, popped))
        // Themes, then colors.
        let turn = { (at: Double, d: Double) in smooth(p(t, at, at + d)) }; desk.wear(mono: turn(F.mono, 0.4), dot: turn(F.dot, 0.4), colors: F.colors.map { turn($0, 0.2) })
        // Every app menu but the app's own name goes at once.
        desk.menus.opacity = 1 - smooth(p(t, 12.3, 12.55))
        desk.light.isHidden = t < F.light + 0.06 || t >= F.dark
        reflect(t); pointer(t)

        let start = smooth(p(t, 0.1, 1.1)), cam = camera(t), near = min(1, 26 / cam.dist)
        var o = Pose(cam: cam); o.open = 108; o.exposure = start; o.boost = desk.light.isHidden ? 3.2 : 1.8; o.fill = smooth(p(cam.dist, 30, 66)); o.focus = V3(Float(cam.x), Float(cam.y), Float(cam.z)); o.aperture = mix(0.05, 0.11, p(near, 0.35, 1)) * (1 - last); o.room = mix(0.9, 1.5, o.fill) * (1 - last)
        return o
    }
    /// The picture grows out of its card and back into it. The edges with further to go lead, and corners swell with speed.
    private func reflect(_ t: Double) {
        let F = Film.self; guard t >= F.mirror, t < F.unmirror + 0.6 else { return desk.reflect(nil, corner: 0, focus: 0, controls: 0, t) }
        let home = CGRect(x: 16, y: Desk.tall - 342, width: 160, height: 104), full = CGRect(x: 0, y: 0, width: Desk.w, height: Desk.tall), out = t < F.unmirror
        let edge = { (lead: Bool) -> Double in let at = t - (out ? F.mirror : F.unmirror), k = lead == out ? spring(at, 0.28, 0.72) : spring(at, 0.36, 0.8); return out ? min(1, k) : max(0, 1 - k) }
        let far = edge(true), near = edge(false), l = mix(home.minX, 0, near), r = mix(home.maxX, full.maxX, far), b = mix(home.minY, 0, near), top = mix(home.maxY, full.maxY, far), way = min(far, near)
        desk.reflect(CGRect(x: l, y: b, width: r - l, height: top - b), corner: mix(10, 16, way) + 40 * sin(max(far, near) * .pi) * (1 - way), focus: out ? smooth(p(t, F.mirror + 0.26, F.mirror + 0.56)) : 1 - smooth(p(t, F.unmirror, F.unmirror + 0.24)), controls: out ? p(way, 0.92, 1) : 0, t)
        desk.mirror.opacity = out ? 1 : p(way, 0, 0.08)
    }
    /// The pointer glides between clicks and rests out of sight.
    private func pointer(_ t: Double) {
        let F = Film.self, stops: [(Double, Double, Double, Double)] = [(2.9, 3.85, -34, -34), (4.7, 5.8, 150, 223), (6.4, 7.35, 134, -40), (10.0, 11.1, 134, -68), (13.4, 14.5, 84, -128), (15.7, 16.6, 132, -128), (17.6, 18.65, 158, 30)]
        var x = 70.0, y = -160.0; for s in stops { let k = glide(p(t, s.0, s.1)); x = mix(x, s.2, k); y = mix(y, s.3, k) + sin(k * .pi) * 8 }
        y += 149 * glide(p(t, F.grab + 0.05, F.drop - 0.1)); let off = glide(p(t, 19.8, 20.7)); x += 130 * off; y -= 330 * off
        desk.point(x, y); let lit = desk.light.isHidden ? 1.0 : 0; desk.cursor.opacity = p(t, 2.9, 3.1) * (1 - p(t, F.shut, F.shut + 0.1) + p(t, F.reopen, F.reopen + 0.15)) * (1 - p(t, 20.4, 20.7)) * lit; desk.cursor.isHidden = desk.cursor.opacity <= 0
    }

    // MARK: Words
    /// Set as the app sets a card: a white title over one grey line.
    func overlay(_ t: Double, _ c: CGContext) {
        caption("Console 1.5", "What’s new", t, 0.4, 1.9, c)
        caption("Mirror", "Live camera preview", t, 4.3, 6.1, c)
        caption("Flashlight", "Bright white screen", t, 8.1, 9.6, c)
        caption("Hide app menus", "Hover menu bar to show", t, 11.6, 13.1, c)
        caption("Open ports", "Peek at what’s running, then kill it", t, 15.0, 17.5, c)
        caption("Reorder sections", "Drag them into place", t, 18.3, 20.0, c)
        caption("Themes", "Glass, Mono & Dot", t, 20.6, 22.5, c)
        caption("Toggle colors", "Pick from eight", t, 22.75, 24.6, c)
        // The menu bar icon becomes the logo, in place, and is all that's left.
        let k = smooth(p(t, 25.95, 26.2)), fade = 1 - smooth(p(t, 26.8, 27.3)); guard k > 0 else { return }
        c.setFillColor(gray(0, k)); c.fill(CGRect(x: 0, y: 0, width: W, height: H)); let s = 18 / 173 * W; c.saveGState(); c.setAlpha(k * fade); c.draw(logo, in: CGRect(x: W / 2 - s / 2, y: H / 2 - s / 2, width: s, height: s)); c.restoreGState()
    }
    private func caption(_ title: String, _ detail: String, _ t: Double, _ a: Double, _ b: Double, _ c: CGContext) {
        for (i, (s, size, weight, white)) in [(title, 39.0, 500, 1.0), (detail, 36.0, 400, 0.56)].enumerated() {
            let k = outCubic(p(t, a + Double(i) * 0.08, a + 0.5 + Double(i) * 0.08)) * (1 - smooth(p(t, b - 0.25, b))); guard k > 0 else { continue }
            c.saveGState(); c.setAlpha(k); c.setShadow(offset: .zero, blur: 40, color: gray(0, 0.8)); c.textPosition = CGPoint(x: 96, y: 144 - Double(i) * 48 - (1 - k) * 8); CTLineDraw(line(s, geist(size, weight), gray(white)), c); c.restoreGState()
        }
    }
}
