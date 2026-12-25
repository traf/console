import AppKit
import SceneKit

/// The whole film as a function of time, at 120 beats a minute. One laptop, one shot, no cuts, all from its menu bar.
final class Film {
    /// The parts it's filmed in, by frame, and how many rays each point gets: more where the room shows.
    static let shots: [(name: String, from: Int, to: Int, samples: Int)] = [("open", 0, 402, 2), ("lid", 402, 714, 7), ("desk", 714, 1470, 2)]
    let desk = Desk(), logo = load("logo")
    /// Clicks, by what they flip, and the lid. `morning` is when the display changes behind the closed lid.
    static let open = 2.5, stim = 4.5, plus = 6.5, override = 13.5, clear = 16.0, quit = 18.0, sweep = 20.0, away = 21.25, shutting = 7.7, closed = 8.5, morning = 9.4, opening = 10.3, opened = 11.5

    // MARK: Camera
    /// Facing the display: centered on a point in the app's space, showing `width` points across.
    static func on(_ x: Double, _ y: Double, _ width: Double, _ yaw: Double = 0, _ pitch: Double = 0, _ roll: Double = 0) -> Cam {
        let p = Laptop.world(x, y, open: 108); return Cam(x: Double(p.x), y: Double(p.y), z: Double(p.z), dist: width * Double(Laptop.k) / 2 / (tan(Cam.fov * .pi / 360) * Double(W / H)), yaw: yaw, pitch: pitch - 18, roll: roll)
    }
    static let wide = Cam(x: 0, y: 7.4, z: -1.5, dist: 74, yaw: 24, pitch: -13), shut = Cam(x: 0, y: 1.6, z: 0.5, dist: 58, yaw: 32, pitch: -11)
    /// Each move starts before the last one lands, so the camera never stops.
    static let moves: [(from: Double, to: Double, Cam)] = [
        (0, 3.2, on(34, 270, 330, 20, 5, 0)), (2.3, 3.8, on(20, 70, 860, 13, 1, 0)), (3.1, 4.9, on(-130, 146, 640, -13, 1, 0)), (4.8, 6.7, on(34, 172, 500, 12, 2, 0)),
        (6.6, 8.3, wide), (7.5, 9.7, shut), (9.2, 11.4, Cam(x: 0, y: 8.4, z: -2, dist: 68, yaw: 10, pitch: -13)), (10.5, 12.5, on(-34, 256, 340, -17, 5, 0)), (12.2, 13.7, on(-116, 124, 740, -11, 1, 0)),
        (14.7, 16.2, on(-500, -176, 1700, -5, 1, 0)), (16.5, 18.0, on(-130, 78, 850, -10, 1, 0)), (18.6, 20.1, on(-122, 50, 920, 9, 1, 0)), (21.05, 22.5, on(0, 278, 173)),
    ]
    private func camera(_ t: Double) -> Cam {
        var c = Film.on(150, 277, 300, 34, 9, 2); for m in Film.moves { c = c.to(m.2, glide(p(t, m.from, m.to))) }
        c.yaw += 1.4 * sin(t * 0.6) * (1 - glide(p(t, 21.05, 22.5))); return c
    }
    private func ease(_ x: Double) -> Double { glide(x) }

    // MARK: Action
    /// Sets the display for a moment and says how to film it.
    func pose(_ t: Double) -> Pose {
        let F = Film.self, woke = t >= F.morning, press = Desk.Card.press
        // The panel drops from its icon, as the app's does.
        let shown = p(t, F.open, F.open + 0.1) * (1 - p(t, F.away, F.away + 0.12)), k = spring(t - F.open, 0.3, 0.86)
        desk.panel.isHidden = shown <= 0; desk.panel.opacity = shown; desk.panel.pivot = SCNMatrix4MakeTranslation(0, Desk.top, 0); desk.panel.position = SCNVector3(0, Desk.top, 0); desk.panel.size(mix(0.94, 1, k))
        desk.capsule.opacity = shown
        desk.stim.state(t - F.stim, press(t, F.stim)); desk.plus.state(t - F.plus, press(t, F.plus)); desk.override.state(t - F.override, press(t, F.override)); desk.desktop.state(t - F.clear, press(t, F.clear))
        let last = p(t, F.away - 0.1, F.away + 0.7); desk.badge(t > F.away + 0.3 ? 0 : t > F.plus + 0.04 ? 2 : t > F.stim + 0.04 ? 1 : 0)
        // The system's own pill, there from morning until the switch says otherwise.
        let gone = t - F.override - 0.16; desk.pill.isHidden = !woke || gone > 0.5; desk.pill.scale = SCNVector3(max(0.001, 1 - inOut(p(gone, 0, 0.34))), mix(1, 0.86, p(gone, 0, 0.3)), 1); desk.pill.opacity = 1 - p(gone, 0.2, 0.34)
        // Files settle back into nothing, nearest the pointer first.
        desk.stuff.isHidden = t > F.clear + 0.8
        for f in desk.files { let d = hypot(f.position.x + 84, f.position.y + 36) / 1300 * 0.34, q = ease(p(t, F.clear + 0.05 + d, F.clear + 0.3 + d)); f.opacity = 1 - q; f.size(1 - 0.16 * q) }
        // A night passes in the corner of the screen.
        let m = Int(mix(21 * 60 + 41, 30 * 60 + 41, smooth(p(t, 5.0, 6.1)))), h = (m / 60) % 24; desk.time(woke ? "Tue Jun 10  9:41 AM" : String(format: "%@  %d:%02d %@", m >= 1440 ? "Tue Jun 10" : "Mon Jun 9", (h + 11) % 12 + 1, m % 60, h < 12 ? "AM" : "PM"))
        desk.rest.opacity = 1 - last; desk.wall.opacity = 1 - last
        // Down the panel: the app holding the most memory, then the junk. Each stop leaves the title clear.
        desk.page.position.y = mix(mix(0, 322, glide(p(t, 16.8, 17.8))), 570, glide(p(t, 18.75, 19.75)))
        let quit = F.quit + 0.45, swept = F.sweep + 0.45; desk.apps.show(t, over: 17.6, click: F.quit, done: quit); desk.clear.show(t, over: 19.6, click: F.sweep, done: swept)
        let roll = { (i: Int, a: String, b: String, at: Double) in self.desk.readings[i].show(a, b, smooth(p(t, at, at + 0.32))) }
        roll(0, woke ? "26/32 GB used" : "18/32 GB used", woke ? "15/32 GB used" : "18/32 GB used", quit); roll(1, woke ? "9%" : "12%", woke ? "4%" : "12%", quit); roll(2, "186 GB free", "200 GB free", swept); roll(3, "27 GB to clean", "13 GB to clean", swept)
        pointer(t)

        let start = smooth(p(t, 0.1, 1.1)), down = p(t, F.shutting, F.closed), up = smooth(p(t, F.opening, F.opened)), angle = down < 1 ? 108 * (1 - pow(down, 2.1) * (3.1 - 2.1 * down)) : 108 * up
        let low = smooth(p(t, F.shutting, F.closed + 0.2)) * (1 - up), cam = camera(t), near = min(1, 26 / cam.dist), aim = V3(Float(cam.x), Float(cam.y), Float(cam.z))
        var o = Pose(cam: cam); o.open = max(0, angle); o.exposure = start; o.boost = 3.2; o.fill = smooth(p(cam.dist, 30, 66))
        o.focus = aim + (V3(-2, 1.4, 9) - aim) * Float(low); o.aperture = mix(mix(0.05, 0.11, p(near, 0.35, 1)), 0.1, low) * (1 - last)
        o.room = mix(mix(0.9, 1.5, o.fill), 0.7, low) * (1 - last); o.seam = down < 1 ? smooth(p(down, 0.87, 1)) : 1 - smooth(p(angle, 0, 6)); o.keys = 1 - low
        return o
    }
    /// The pointer glides between clicks and rests out of sight.
    private func pointer(_ t: Double) {
        let F = Film.self, stops: [(Double, Double, Double, Double)] = [(1.5, 2.4, 2, 274), (3.3, 4.4, -32, 142), (5.5, 6.4, 136, 142), (12.5, 13.4, 136, -8), (14.9, 15.9, -32, -8), (16.8, 17.75, 143, 47), (18.8, 19.75, 142, -106)]
        var x = 96.0, y = 176.0; for s in stops { let k = glide(p(t, s.0, s.1)); x = mix(x, s.2, k); y = mix(y, s.3, k) + sin(k * .pi) * 8 }
        desk.point(x, y); desk.cursor.opacity = p(t, 1.5, 1.7) * (1 - p(t, F.away - 0.1, F.away + 0.1)); desk.cursor.isHidden = desk.cursor.opacity <= 0
    }

    // MARK: Words
    /// Set as the app sets a card: a white title over one grey line.
    func overlay(_ t: Double, _ c: CGContext) {
        caption("Console", "A tiny control panel for your Mac", t, 0.5, 2.3, c)
        caption("Stay awake", "One click in the menu bar", t, 3.8, 5.4, c)
        caption("Lid closed", "Still awake", t, 8.7, 10.3, c)
        caption("Protection Override", "Gone from the menu bar", t, 13.7, 15.1, c)
        caption("Free up memory", "Quit the biggest apps", t, 17.2, 18.9, c)
        caption("Clear the junk", "14 GB back in one click", t, 19.3, 21.0, c)
        // The menu bar icon becomes the logo, in place, and is all that's left.
        let k = smooth(p(t, 22.45, 22.7)), fade = 1 - smooth(p(t, 23.7, 24.2)); guard k > 0 else { return }
        c.setFillColor(gray(0, k)); c.fill(CGRect(x: 0, y: 0, width: W, height: H)); let s = 18 / 173 * W; c.saveGState(); c.setAlpha(k * fade); c.draw(logo, in: CGRect(x: W / 2 - s / 2, y: H / 2 - s / 2, width: s, height: s)); c.restoreGState()
    }
    private func caption(_ title: String, _ detail: String, _ t: Double, _ a: Double, _ b: Double, _ c: CGContext) {
        for (i, (s, size, weight, white)) in [(title, 39.0, 500, 1.0), (detail, 36.0, 400, 0.56)].enumerated() {
            let k = outCubic(p(t, a + Double(i) * 0.08, a + 0.5 + Double(i) * 0.08)) * (1 - smooth(p(t, b - 0.25, b))); guard k > 0 else { continue }
            c.saveGState(); c.setAlpha(k); c.setShadow(offset: .zero, blur: 40, color: gray(0, 0.8)); c.textPosition = CGPoint(x: 96, y: 144 - Double(i) * 48 - (1 - k) * 8); CTLineDraw(line(s, geist(size, weight), gray(white)), c); c.restoreGState()
        }
    }
}
