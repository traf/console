import ConsoleKit
import SwiftUI

/// The picture's shape on its way between its card and the whole panel. Every edge is on a spring of its own: the ones
/// with further to go shoot ahead and pull the rest along, and corners swell with speed, so it moves like a liquid.
struct Morph {
    /// The card, or the Mac's camera when there's no card to see.
    let home: CGRect
    /// It can change on the way, such as when another shape is picked.
    var full: CGRect
    /// The card's own corner.
    let homeCorner: CGFloat
    /// Fades in place, for people who prefer less motion.
    var isStill = false
    /// How far along each edge is: 0 at home, 1 at full size, where it stops dead. Springing back from there would show
    /// the panel's own edge around it.
    private var left = Glide(), right = Glide(), bottom = Glide(), top = Glide()

    init(home: CGRect, full: CGRect, homeCorner: CGFloat = Theme.Radius.inset, isStill: Bool = false) {
        self.home = home
        self.full = full
        self.homeCorner = homeCorner
        self.isStill = isStill
    }

    var frame: CGRect {
        guard !isStill else { return full }
        let left = mix(home.minX, full.minX, left.value), right = mix(home.maxX, full.maxX, right.value)
        let bottom = mix(home.minY, full.minY, bottom.value), top = mix(home.maxY, full.maxY, top.value)
        return CGRect(x: left, y: bottom, width: max(right - left, 0), height: max(top - bottom, 0))
    }

    /// The card's corner at home and the panel's at full size, and rounder the faster it moves in between. That wears off
    /// on the way, so it fits the panel's corner as the last edge lands.
    var corner: CGFloat {
        guard !isStill else { return Theme.Radius.panel }
        let speed = edges.map { abs($0.speed) }.max() ?? 0
        let way = min(max(slowest, 0), 1)
        let swell = Theme.Radius.swell * min(speed / Theme.Motion.swellSpeed, 1) * (1 - way)
        let rest = mix(homeCorner, Theme.Radius.panel, way)
        return min(rest + swell, min(frame.width, frame.height) / 2)
    }

    /// It turns into the card over the last stretch, instead of covering it.
    var opacity: CGFloat { min(max(isStill ? slowest : furthest / Theme.Motion.landing, 0), 1) }

    /// The edge that's least far along, and the one that's most.
    var slowest: CGFloat { edges.map(\.value).min() ?? 0 }
    private var furthest: CGFloat { edges.map(\.value).max() ?? 0 }
    private var edges: [Glide] { [left, right, bottom, top] }

    /// Moves it along by `time`. True once it's there. On the way back that's as soon as it's out of sight.
    mutating func move(open: Bool, for time: TimeInterval) -> Bool {
        let isRightAhead = full.maxX - home.maxX >= home.minX - full.minX
        let isTopAhead = full.maxY - home.maxY >= home.minY - full.minY
        let target: CGFloat = open ? 1 : 0
        let spring = { (isAhead: Bool) in isAhead ? Theme.Motion.reach : Theme.Motion.trail }
        let settled = [
            left.move(to: target, with: spring(!isRightAhead), for: time, limit: 1),
            right.move(to: target, with: spring(isRightAhead), for: time, limit: 1),
            bottom.move(to: target, with: spring(!isTopAhead), for: time, limit: 1),
            top.move(to: target, with: spring(isTopAhead), for: time, limit: 1),
        ]
        if !open, furthest < 0.002 {
            (left, right, bottom, top) = (Glide(), Glide(), Glide(), Glide())
            return true
        }
        return settled.allSatisfy { $0 }
    }

    private func mix(_ from: CGFloat, _ to: CGFloat, _ part: CGFloat) -> CGFloat { from + (to - from) * part }
}

extension CGRect {
    /// The smallest of a shape that covers it. It grows down and to both sides, but stays on the screen.
    func covered(by ratio: Ratio, within screen: CGRect) -> CGRect {
        guard let shape = ratio.value else { return self }
        let left = min(screen.minX, minX), right = max(screen.maxX, maxX), bottom = min(screen.minY, minY)
        let width = max(min((height * shape).rounded(), right - left), width)
        let height = max(min((width / shape).rounded(), maxY - bottom), height)
        let x = min(max(midX - width / 2, left), right - width)
        return CGRect(x: x, y: maxY - height, width: width, height: height)
    }

    /// Part of the way to another one.
    func moved(to other: CGRect, by part: CGFloat) -> CGRect {
        CGRect(
            x: minX + (other.minX - minX) * part, y: minY + (other.minY - minY) * part,
            width: width + (other.width - width) * part, height: height + (other.height - height) * part)
    }
}

/// A value on a spring. It keeps its speed when it's sent elsewhere halfway, so changing your mind looks smooth.
struct Glide {
    private(set) var value: CGFloat = 0
    private(set) var speed: CGFloat = 0

    init(_ value: CGFloat = 0) { self.value = value }

    /// True once it has settled. It never goes past `limit`, and loses its speed there.
    mutating func move(
        to target: CGFloat, with spring: Spring, for time: TimeInterval, limit: CGFloat = .infinity
    ) -> Bool {
        spring.update(value: &value, velocity: &speed, target: target, deltaTime: time)
        if value >= limit { (value, speed) = (limit, 0) }
        guard abs(value - target) < 0.0005, abs(speed) < 0.01 else { return false }
        (value, speed) = (target, 0)
        return true
    }
}
