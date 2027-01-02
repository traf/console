import AppKit
import SwiftUI
import Testing

@testable import Console
@testable import ConsoleKit
@testable import Stim

/// The phone's `theme.css` is the app's own tokens and icons, so the two always look the same. `scripts/phone.sh` writes
/// it, and these fail until it's run.
@MainActor
struct PhoneThemeTests {
    private static let apps = URL(filePath: #filePath).appending(path: "../../..").standardized
    private let file = apps.appending(path: "phone/web/theme.css")
    private let source = apps.appending(path: "mac/Sources/Console/Interface/Style/Theme.swift")

    @Test func theCopyIsUpToDate() throws {
        let fresh = try css()
        if ProcessInfo.processInfo.environment["WRITE_PHONE_THEME"] != nil {
            try fresh.write(to: file, atomically: true, encoding: .utf8)
        }
        #expect(try stable(String(contentsOf: file, encoding: .utf8)) == stable(fresh), "Run scripts/phone.sh")
    }

    /// A token that's missing leaves a hole on the phone that nothing else would notice.
    @Test func thePhoneOnlyUsesTokensItHas() throws {
        let style = try String(
            contentsOf: file.deletingLastPathComponent().appending(path: "style.css"), encoding: .utf8)
        let known = Set(try css().matches(of: /--([a-z-]+):/).map { String($0.1) })
        let used = Set(style.matches(of: /var\(--([a-z-]+)/).map { String($0.1) })
        #expect(used.subtracting(known).subtracting(["finger", "top", "art"]) == [])
    }

    @Test func thePhoneHasStimsIcons() {
        let used = Stim().cards.compactMap { if case .icon(let icon) = $0.glyph { icon } else { nil } }
        #expect(used.count == 2 && used.allSatisfy(icons.contains))
    }

    // MARK: Writing it

    private let icons: [Icon] = [.logo, .phone, .exclamationTriangle, .zap, .lightning]

    /// The colors macOS picks can change with its version, so they're written but not compared.
    private func stable(_ css: String) -> [Substring] {
        css.split(separator: "\n").filter { !$0.contains("macOS") }
    }

    private func css() throws -> String {
        let block = { (selector: String, lines: [String]) in "\(selector) {\n\(lines.map { "  \($0)\n" }.joined())}\n" }
        // Each theme only says what it has of its own, over Glass's.
        let glass = try own(.glass)
        let others = try [Look.mono, .dot].map { look in
            block(":root[data-look=\"\(look.rawValue)\"]", try own(look).filter { !glass.contains($0) })
        }
        return "/* Written by scripts/phone.sh from the Mac app's `Theme`. Don't edit it here. */\n"
            + block(":root", try sizes + type() + motion() + colors + glass) + others.joined()
    }

    private var sizes: [String] {
        typealias Space = Theme.Space
        typealias Size = Theme.Size
        let sizes: [(String, CGFloat)] = [
            ("edge", Space.edge), ("inset", Space.inset), ("gap", Space.gap), ("compact", Space.compact),
            ("lines", Space.lines), ("header", Size.header),
            ("control", Size.control), ("chip", Size.chip), ("icon", Size.icon), ("mark", Size.mark),
            ("line", Size.line), ("info", Size.info),
        ]
        return sizes.map { "--\($0): \(number($1))px;" } + [
            "--panel-solid: \(number(Theme.Palette.panelSolid * 100))%;",
            "--disabled: \(Theme.Palette.behind);", "--press-scale: \(Theme.Motion.pressScale);",
            "--sheen-width: \(number(Theme.Motion.sheenWidth * 100))%;",
            "--sheen-height: \(number(Theme.Motion.sheenHeight * 100))%;",
            "--sheen-angle: \(Theme.Motion.sheenAngle)deg;",
        ]
    }

    /// What a theme decides.
    private func own(_ look: Look) throws -> [String] {
        let toggle: CGSize, knob: CGSize
        switch look {
        case .glass:
            toggle = CGSize(width: Theme.Size.switchWidth, height: Theme.Size.switchHeight)
            knob = Theme.Size.switchHandle
        case .mono: (toggle, knob) = (Theme.Mono.toggle, Theme.Mono.knob)
        case .dot:
            toggle = Theme.Dot.toggle
            knob = CGSize(width: toggle.height, height: toggle.height)
        }
        let isGlass = look == .glass
        let sizes: [(String, CGFloat)] = [
            ("card", look.cardHeight), ("card-icon", look.cardIcon), ("radius", look.radius),
            ("radius-chip", look == .mono ? 0 : Theme.Size.chip / 2), ("radius-switch", isGlass ? toggle.height : 0),
            ("switch-width", toggle.width), ("switch-height", toggle.height),
            ("switch-knob-width", knob.width), ("switch-knob-height", knob.height),
            ("tracking", look == .mono ? Theme.Mono.tracking : 0),
        ]
        let secondary = Color(nsColor: .secondaryLabelColor)
        let surfaces = [("panel", look.panel), ("glass", look.glass), ("glass-on", look.glassOn)].flatMap {
            name, glass in
            [
                "--\(name)-top: \(css(glass.light.top, glass.dark.top));",
                "--\(name)-bottom: \(css(glass.light.bottom, glass.dark.bottom));",
            ]
        }
        let off: [String]
        switch look {
        case .glass:
            off = [
                "--switch-off: \(css(Color(nsColor: .quaternaryLabelColor))); /* macOS */",
                "--knob-off: \(css(Theme.Palette.knob));", "--knob-on: \(css(Theme.Palette.knob));",
            ]
        case .mono:
            off = [
                "--switch-off: \(css(look.well.light.top, look.well.dark.top));",
                "--knob-off: \(css(secondary)); /* macOS */", "--knob-on: \(css(Theme.Palette.knob));",
            ]
        case .dot:
            off = [
                "--switch-off: \(css(Theme.Dot.off));", "--knob-off: \(css(secondary)); /* macOS */",
                "--knob-on: \(css(Theme.Dot.knob));",
            ]
        }
        let (columns, rows) = (Theme.Dot.toggleColumns, Theme.Dot.toggleRows)
        let dots = { (columns: Int, size: CGSize) in
            self.image(DotMatrix(columns: columns, rows: rows, isRounded: true), size: size)
        }
        let times = try spring()
        return sizes.map { "--\($0): \(number($1))px;" } + surfaces + off + [
            "--glass-edge-top: \(css(look.glass.edge.top));", "--glass-edge-bottom: \(css(look.glass.edge.bottom));",
            "--switch-on: \(number(look == .dot ? Theme.Dot.track * 100 : 100))%;",
            "--switch-mask: \(look == .dot ? dots(columns, toggle) : "none");",
            "--knob-mask: \(look == .dot ? dots(rows, knob) : "none");",
            // Across a column at a time.
            "--time-knob: \(look == .dot ? times.response : times.settled)s;",
            "--ease-knob: \(look == .dot ? "steps(\(columns - rows))" : times.curve);",
            "--font-name: \(try font(look == .mono ? "label" : "title"));",
            "--font-about: \(try font(look == .mono ? "sublabel" : "detail"));",
            "--case: \(look == .mono ? "uppercase" : "none");",
        ] + icons.map { "--art-\($0.rawValue): \(art($0, look));" }
    }

    private func art(_ icon: Icon, _ look: Look) -> String {
        // Too small for dots.
        if look == .dot, icon != .exclamationTriangle {
            let side = Theme.Dot.icon
            return image(DottedImage(image: icon.image(), side: side), size: CGSize(width: side, height: side))
        }
        return url(icon.artwork(look == .mono ? .square : .round))
    }

    /// A shape made of dots, as a picture.
    private func image(_ shape: some Shape, size: CGSize) -> String {
        var dots: [CGRect] = []
        var current = CGRect.null
        shape.path(in: CGRect(origin: .zero, size: size)).forEach { element in
            switch element {
            case .move(let point): current = CGRect(origin: point, size: .zero)
            case .line(let point), .quadCurve(let point, _), .curve(let point, _, _):
                current = current.union(CGRect(origin: point, size: .zero))
            case .closeSubpath: dots.append(current)
            }
        }
        let circles = dots.map {
            "<circle cx=\"\(number($0.midX))\" cy=\"\(number($0.midY))\" r=\"\(number($0.width / 2))\"/>"
        }
        let view = "viewBox=\"0 0 \(number(size.width)) \(number(size.height))\""
        return url("<svg xmlns=\"http://www.w3.org/2000/svg\" \(view)>\(circles.joined())</svg>")
    }

    private func url(_ svg: String) -> String {
        "url(\"data:image/svg+xml;base64,\(Data(svg.utf8).base64EncodedString())\")"
    }

    /// Fonts and animations can't be asked what they're made of, so these are read from where they're written.
    private func font(_ name: String) throws -> String {
        let theme = try String(contentsOf: source, encoding: .utf8)
        let line = try Regex("static let \(name) = geist\\(\"([^\"]+)\", size: (\\d+), weight: (\\d+)\\)")
        let match = try #require(theme.firstMatch(of: line))
        let part = { (index: Int) in String(match.output[index].substring ?? "") }
        return "\(part(3)) \(part(2))px \"\(part(1))\""
    }

    private func type() throws -> [String] {
        try ["label", "title", "detail", "step"].map { "--font-\($0): \(try font($0));" }
    }

    private func spring() throws -> (response: String, settled: String, curve: String) {
        let theme = try String(contentsOf: source, encoding: .utf8)
        let toggle = try #require(
            theme.firstMatch(
                of: /static let toggle = Animation\.spring\(response: ([\d.]+), dampingFraction: ([\d.]+)\)/))
        let spring = Spring(response: Double(toggle.1)!, dampingRatio: Double(toggle.2)!)
        return (String(toggle.1), number(settling(spring)), curve(spring))
    }

    private func motion() throws -> [String] {
        let theme = try String(contentsOf: source, encoding: .utf8)
        let times = try ["press", "page", "sweep"].map { name in
            let line = try Regex("static let \(name) = Animation\\.\\w+\\(duration: ([\\d.]+)\\)")
            return "--time-\(name): \(try #require(theme.firstMatch(of: line)).output[1].substring ?? "")s;"
        }
        return times + ["--time-toggle: \(try spring().settled)s;", "--ease-toggle: \(try spring().curve);"]
    }

    private func settling(_ spring: Spring) -> TimeInterval { spring.settlingDuration(target: 1.0, epsilon: 0.002) }

    /// A spring as CSS has them: where it is at even steps until it settles.
    private func curve(_ spring: Spring) -> String {
        let steps = 24
        let points = (0..<steps).map {
            number(spring.value(target: 1.0, time: settling(spring) * Double($0) / Double(steps)))
        }
        return "linear(\((points + ["1"]).joined(separator: ", ")))"
    }

    private var colors: [String] {
        typealias Palette = Theme.Palette
        let mac: [(String, Color)] = [
            ("text", Palette.on), ("text-secondary", Color(nsColor: .secondaryLabelColor)),
            ("backdrop", Color(nsColor: .windowBackgroundColor)),
            // Until the Mac says which. Not the accent color of whoever ran the script.
            ("tint", Color(nsColor: .systemBlue)),
        ]
        return mac.map { "--\($0): \(css($1)); /* macOS */" }
            + [("on-text", Palette.onText), ("sheen", Palette.sheen)].map { "--\($0): \(css($1));" }
    }

    private func css(_ color: Color) -> String { css(NSColor(color), NSColor(color)) }

    private func css(_ light: NSColor, _ dark: NSColor) -> String {
        let (light, dark) = (css(light, in: .aqua), css(dark, in: .darkAqua))
        return light == dark ? light : "light-dark(\(light), \(dark))"
    }

    private func css(_ color: NSColor, in appearance: NSAppearance.Name) -> String {
        var text = ""
        NSAppearance(named: appearance)?.performAsCurrentDrawingAppearance {
            guard let color = color.usingColorSpace(.sRGB) else { return }
            let parts = [color.redComponent, color.greenComponent, color.blueComponent].map {
                "\(Int(($0 * 255).rounded()))"
            }
            text = "rgb(\(parts.joined(separator: " ")) / \(number(color.alphaComponent)))"
        }
        return text
    }

    private func number(_ value: Double) -> String {
        let rounded = (value * 1000).rounded() / 1000
        return rounded == rounded.rounded() ? "\(Int(rounded))" : "\(rounded)"
    }
}
