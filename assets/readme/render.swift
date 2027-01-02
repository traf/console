import AppKit
import ConsoleKit
import SwiftUI
import Vision

// Everything here is made up. Never put a real Mac's numbers, apps or files in the README.

let power = [
    Card(icon: .zap, title: "Stim", detail: "Display stays awake", isOn: true) {},
    Card(icon: .lightning, title: "Stim+", detail: "Awake with lid closed", isOn: false) {},
]
let tools = [
    Card(icon: .camera, title: "Mirror", detail: "Live camera preview", isOn: false) {},
    Card(icon: .torch, title: "Flashlight", detail: "Bright white screen", isOn: false) {},
]
let interface = [
    Card(icon: .layoutBottom, title: "Hide Dock", detail: "Hover edge to show", isOn: true) {},
    Card(icon: .wallpaper, title: "Hide desktop items", detail: "Icons & widgets", isOn: false) {},
    Card(icon: .layoutTop, title: "Hide menu bar", detail: "Move cursor up to show", isOn: false) {},
    Card(icon: .menu, title: "Hide app menus", detail: "Hover menu bar to show", isOn: true) {},
    Card(
        glyph: Bundle(
            path: "/System/Library/PrivateFrameworks/UniversalAccess.framework/Resources/AXVisualSupportAgent.app")?
            .image(forResource: "autonomous-control").map(Glyph.image) ?? .icon(.eyeSlash),
        title: "Hide override icon", detail: "Protection Override", isOn: true
    ) {},
]
let activity = [
    Meter(icon: .chip, title: "Memory", value: "18/32 GB used", short: "18/32 GB", share: 18 / 32),
    Meter(icon: .processor, title: "CPU", value: "12%", share: 0.12),
]
let usage = [
    Meter(icon: .claude, title: "Claude", value: "38% now, 71% week", share: 0.71),
    Meter(icon: .openai, title: "Codex", value: "12% now, 24% week", share: 0.24),
]
typealias Entry = (icon: Icon, title: String, detail: String?, value: String)
let junk: [Entry] = [
    (.hammer, "Build files", nil, "11.8 GB"), (.phone, "Simulators", nil, "6.4 GB"),
    (.package, "Package downloads", nil, "3.7 GB"), (.apps, "App caches", nil, "2.2 GB"),
]
let ports: [Entry] = [
    (.console, "shop", "next · apps/web", "3000"), (.console, "shop", "wrangler · apps/api", "8787"),
    (.console, "portfolio", "vite", "5173"), (.console, "postgres", nil, "5432"),
]

/// The app's `Look`, without what only its views need.
enum ReadmeLook: CaseIterable { case glass, mono, dot }

extension CGPath {
    /// The frame of each circle in a path made of them.
    func applyDots(_ body: (CGRect) -> Void) {
        for circle in componentsSeparated() { body(circle.boundingBoxOfPath) }
    }
}

/// One picture's SVG. GitHub allows no fonts or scripts in one, so text is drawn as outlines, each stored once, and
/// motion is CSS. Points are the app's own, from the top left.
@MainActor final class Picture {
    let dark: Bool
    private var parts: [String: (id: String, svg: String)] = [:]
    private var order: [String] = []
    private var body = ""
    private var isLive = false
    private var fit: CGFloat = 1

    init(dark: Bool) { self.dark = dark }

    /// The panel's text, details and labels, as macOS draws them: `.primary`, `.secondary` and `.tertiary`.
    var primary: NSColor { NSColor(white: dark ? 1 : 0, alpha: 1) }
    var secondary: NSColor { NSColor(white: dark ? 0.56 : 0.42, alpha: 1) }
    var tertiary: NSColor { NSColor(white: dark ? 0.36 : 0.6, alpha: 1) }
    /// The page's own: its headings, the lines under them, and its tiles, picked to sit on GitHub's background.
    var heading: NSColor { NSColor(white: dark ? 1 : 0.0667, alpha: 1) }
    var quiet: NSColor { dark ? hex(0x9198A1) : hex(0x636C76) }

    func hex(_ value: Int) -> NSColor {
        NSColor(
            srgbRed: CGFloat(value >> 16) / 255, green: CGFloat(value >> 8 & 255) / 255,
            blue: CGFloat(value & 255) / 255, alpha: 1)
    }

    // MARK: Writing

    func save(_ name: String, width: CGFloat, height: CGFloat, to folder: URL) throws {
        // Reduced motion, and anything that can't animate, shows every live card on.
        let motion = """
            <style>.off{opacity:0}.knob{transform:translateX(12px)}.sheen{opacity:0}@media(prefers-reduced-motion:no-preference){.on,.off,.knob,.tint,.sheen{animation:8s infinite both;animation-delay:var(--t)}.on{animation-name:on}.off{animation-name:off}.knob{animation-name:knob}.tint{animation-name:tint}.sheen{animation-name:sheen}}@keyframes on{0%,12%{opacity:0}15%,88%{opacity:1}91%,to{opacity:0}}@keyframes off{0%,12%{opacity:1}15%,88%{opacity:0}91%,to{opacity:1}}@keyframes tint{0%,12%{fill:\(css(secondary).color)}15%,88%{fill:\(css(primary).color)}91%,to{fill:\(css(secondary).color)}}@keyframes knob{0%,12%{transform:none;animation-timing-function:cubic-bezier(.3,1.3,.5,1)}15.5%,88%{transform:translateX(12px);animation-timing-function:cubic-bezier(.3,1.3,.5,1)}91.5%,to{transform:none}}@keyframes sheen{0%,12%{opacity:1;transform:translateX(-120%);animation-timing-function:ease-out}19%,to{opacity:1;transform:translateX(180%)}}</style>
            """
        let defs = order.map { parts[$0]!.svg }.joined(separator: "\n")
        let svg = """
            <svg xmlns="http://www.w3.org/2000/svg" width="\(n(width))" height="\(n(height))" viewBox="0 0 \(n(width)) \(n(height))">\(isLive ? motion : "")<defs>
            \(defs)
            </defs>
            \(body)</svg>

            """
        try svg.write(
            to: folder.appending(path: "\(name)-\(dark ? "dark" : "light").svg"), atomically: true, encoding: .utf8)
    }

    private func n(_ value: CGFloat) -> String {
        let rounded = (value * 100).rounded() / 100
        return rounded == rounded.rounded() ? "\(Int(rounded))" : "\(rounded)"
    }

    private func css(_ color: NSColor) -> (color: String, alpha: CGFloat) {
        var out = ("", CGFloat(1))
        NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
            let c = color.usingColorSpace(.sRGB)!
            let parts = [c.redComponent, c.greenComponent, c.blueComponent].map { Int(($0 * 255).rounded()) }
            out = (String(format: "#%02x%02x%02x", parts[0], parts[1], parts[2]), c.alphaComponent)
        }
        return out
    }

    private func paint(_ color: NSColor, _ attribute: String = "fill") -> String {
        let (color, alpha) = css(color)
        return "\(attribute)=\"\(color)\"" + (alpha < 1 ? " \(attribute)-opacity=\"\(n(alpha))\"" : "")
    }

    /// Something used more than once, kept in the file once. Gives back what to call it.
    private func part(_ key: String, _ svg: (String) -> String) -> String {
        if let part = parts[key] { return part.id }
        let id = "p" + String(parts.count, radix: 36)
        parts[key] = (id, svg(id))
        order.append(key)
        return id
    }

    private func gradient(_ top: NSColor, _ bottom: NSColor) -> String {
        let stop = [css(top), css(bottom)].map { "stop-color=\"\($0.color)\" stop-opacity=\"\(n($0.alpha))\"" }
        let id = part("gradient \(stop)") {
            "<linearGradient id=\"\($0)\" x2=\"0\" y2=\"1\"><stop \(stop[0])/><stop offset=\"1\" \(stop[1])/></linearGradient>"
        }
        return "url(#\(id))"
    }

    // MARK: Drawing

    /// Draws `content` at `scale`, from a point of its own.
    func at(_ x: CGFloat, _ y: CGFloat, scale: CGFloat = 1, _ attributes: String = "", _ content: () -> Void) {
        body +=
            "<g transform=\"translate(\(n(x)) \(n(y)))\(scale == 1 ? "" : " scale(\((scale * 100_000).rounded() / 100_000))")\"\(attributes)>"
        content()
        body += "</g>\n"
    }

    func box(_ rect: CGRect, radius: CGFloat = 0, _ fill: String, _ attributes: String = "") {
        body +=
            "<rect x=\"\(n(rect.minX))\" y=\"\(n(rect.minY))\" width=\"\(n(rect.width))\" height=\"\(n(rect.height))\"\(radius > 0 ? " rx=\"\(n(radius))\"" : "") \(fill)\(attributes)/>"
    }

    /// A hairline just inside the shape's edge, like `strokeBorder`.
    private func border(_ rect: CGRect, radius: CGFloat, _ stroke: String) {
        let width = fit == 1 ? "" : " stroke-width=\"\(n(fit))\""
        box(rect.insetBy(dx: fit / 2, dy: fit / 2), radius: radius - fit / 2, "fill=\"none\" \(stroke)\(width)")
    }

    private func glass(_ glass: Theme.Glass, _ attributes: String = "", rect: CGRect, radius: CGFloat) {
        let (top, bottom) = dark ? glass.dark : glass.light
        box(rect, radius: radius, "fill=\"\(gradient(top, bottom))\"", attributes)
    }

    private func edge(_ rect: CGRect, radius: CGFloat) {
        let line = gradient(NSColor(Theme.Palette.edgeTop), NSColor(Theme.Palette.edgeBottom))
        border(rect, radius: radius, "stroke=\"\(line)\"")
    }

    /// The one card on the page: every tile's, whatever the scale it's drawn at. `fit` undoes the panel's smaller one, so
    /// corners and borders match there too.
    private func card(_ rect: CGRect) {
        glass(Theme.Palette.glass, rect: rect, radius: Theme.Radius.inset * fit)
        edge(rect, radius: Theme.Radius.inset * fit)
    }

    private func line(_ text: String, _ font: NSFont, _ tracking: CGFloat) -> CTLine {
        var attributes: [NSAttributedString.Key: Any] = [.font: font]
        // Even a zero here turns off the font's own kerning.
        if tracking != 0 { attributes[.tracking] = tracking }
        return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
    }

    func width(_ text: String, _ font: NSFont, tracking: CGFloat = 0) -> CGFloat {
        CTLineGetTypographicBounds(line(text, font, tracking), nil, nil, nil)
    }

    /// `middle` is the middle of the text's line, which is how both SwiftUI and CSS place it. macOS draws the panel's
    /// small text slightly heavier than its outlines, less so grey on white; `weight` adds that back, in thousandths of
    /// its size.
    func text(
        _ text: String, _ font: NSFont, _ color: NSColor, x: CGFloat, middle: CGFloat, tracking: CGFloat = 0,
        weight: Int = 0
    ) {
        let baseline = middle + (font.ascender + font.descender) / 2
        let stroke = weight > 0 ? " \(paint(color, "stroke")) stroke-width=\"\(weight)\"" : ""
        body +=
            "<g transform=\"translate(\(n(x)) \(n(baseline))) scale(\(font.pointSize / 1000))\" \(paint(color))\(stroke)>"
        for run in CTLineGetGlyphRuns(line(text, font, tracking)) as! [CTRun] {
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count), places = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &places)
            let large = CTFontCreateCopyWithAttributes(font, 1000, nil, nil)
            for (glyph, place) in zip(glyphs, places) {
                guard let path = CTFontCreatePathForGlyph(large, glyph, nil) else { continue }
                let id = part("\(font.familyName!) \(CTFontCopyVariation(font) as Any) \(glyph)") {
                    "<path id=\"\($0)\" d=\"\(outline(path) { (($0.x).rounded(), (-$0.y).rounded()) })\"/>"
                }
                body += "<use href=\"#\(id)\" x=\"\(Int((place.x / font.pointSize * 1000).rounded()))\"/>"
            }
        }
        body += "</g>\n"
    }

    private func outline(_ path: CGPath, _ place: @escaping (CGPoint) -> (CGFloat, CGFloat)) -> String {
        var out = ""
        path.applyWithBlock { element in
            let (letter, count): (String, Int) =
                switch element.pointee.type {
                case .moveToPoint: ("M", 1)
                case .addLineToPoint: ("L", 1)
                case .addQuadCurveToPoint: ("Q", 2)
                case .addCurveToPoint: ("C", 3)
                default: ("Z", 0)
                }
            out +=
                letter
                + (0..<count).map {
                    let p = place(element.pointee.points[$0]); return "\(n(p.0)) \(n(p.1))"
                }
                .joined(separator: " ")
        }
        return out
    }

    func glyph(_ glyph: Glyph, x: CGFloat, y: CGFloat, size: CGFloat, _ color: NSColor, _ attributes: String = "") {
        let id =
            switch glyph {
            case .icon(let icon): part("icon \(icon.rawValue)") { "<g id=\"\($0)\">\(artwork(icon))</g>" }
            case .image(let image), .app(let image):
                part("image \(image.name() ?? "")") {
                    "<path id=\"\($0)\" fill-rule=\"evenodd\" d=\"\(trace(image))\"/>"
                }
            }
        body +=
            "<use href=\"#\(id)\" transform=\"translate(\(n(x)) \(n(y))) scale(\((size / 24 * 10_000).rounded() / 10_000))\" \(paint(color))\(attributes)/>"
    }

    /// An icon's paths, on its 24-point square, to a hundredth of a point.
    private func artwork(_ icon: Icon) -> String {
        paths(icon.svg)
    }

    private func paths(_ svg: String) -> String {
        svg.matches(of: /<path[^>]*>/).map { path in
            String(path.output).replacing(/\ (fill|clip-rule)="[^"]*"/, with: "")
                .replacing(/\d+\.\d+/) { n(CGFloat(Double($0.output)!)) }
        }.joined()
    }

    /// The outline of a symbol macOS only gives out as a picture, on the same square as an icon.
    private func trace(_ image: NSImage) -> String {
        let side = 1200, scale = CGFloat(side) / max(image.size.width, image.size.height)
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: side, height: side).fill()
        let size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
        image.draw(
            in: NSRect(
                x: (CGFloat(side) - size.width) / 2, y: (CGFloat(side) - size.height) / 2, width: size.width,
                height: size.height))
        NSGraphicsContext.current = nil
        let request = VNDetectContoursRequest()
        request.maximumImageDimension = side
        try! VNImageRequestHandler(cgImage: bitmap.cgImage!).perform([request])
        let found = request.results!.first!
        return (0..<found.contourCount).map { index in
            let contour = try! found.contour(at: index).polygonApproximation(epsilon: 0.0008)
            return outline(contour.normalizedPath) { ($0.x * 24, (1 - $0.y) * 24) }
        }.joined()
    }

    // MARK: The app's views

    /// `Tile`, with a switch when `isOn` is set. A live one turns on by itself, `delay` seconds after the first.
    func tile(
        _ icon: Glyph, _ title: String, _ detail: String, isOn: Bool?, delay: Double? = nil, x: CGFloat, y: CGFloat,
        width: CGFloat, color: NSColor = .systemGreen
    ) {
        let rect = CGRect(x: 0, y: 0, width: width, height: Theme.Size.card)
        let inset = Theme.Space.inset, radius = Theme.Radius.inset * fit, live = delay != nil
        isLive = isLive || live
        at(x, y, delay.map { " style=\"--t:\($0)s\"" } ?? "") {
            if live || isOn != true {
                glass(Theme.Palette.glass, live ? " class=\"off\"" : "", rect: rect, radius: radius)
            }
            if live || isOn == true {
                glass(Theme.Palette.glassOn, live ? " class=\"on\"" : "", rect: rect, radius: radius)
            }
            edge(rect, radius: radius)
            glyph(
                icon, x: inset, y: inset, size: Theme.Size.icon, live || isOn == true ? primary : secondary,
                live ? " class=\"tint\"" : "")
            if let isOn {
                let y = inset + (Theme.Size.icon - 16) / 2
                toggle(isOn: isOn, live: live, color, x: width - inset - Theme.Size.switchWidth, y: y)
            }
            let titles = Theme.Typeface.title, details = Theme.Typeface.detail
            let low = rect.height - inset - height(details)
            text(title, titles, primary, x: inset, middle: low - Theme.Space.lines - height(titles) / 2, weight: 16)
            text(detail, details, secondary, x: inset, middle: low + height(details) / 2, weight: dark ? 16 : 0)
            if live { sheen(rect) }
        }
    }

    private func height(_ font: NSFont) -> CGFloat { (font.ascender - font.descender).rounded() }

    /// The native mini switch, measured.
    private func toggle(isOn: Bool, live: Bool, _ color: NSColor, x: CGFloat, y: CGFloat) {
        let track = CGRect(x: x, y: y, width: Theme.Size.switchWidth, height: Theme.Size.switchHeight)
        if live || !isOn { box(track, radius: 8, paint(NSColor(white: dark ? 1 : 0, alpha: dark ? 0.12 : 0.1))) }
        if live || isOn { box(track, radius: 8, paint(color), live ? " class=\"on\"" : "") }
        let knob = CGRect(x: x + 1.5 + (isOn && !live ? 12 : 0), y: y + 1.5, width: Theme.Size.switchHandle.width,
            height: Theme.Size.switchHandle.height)
        box(knob, radius: 6.5, "fill=\"#fff\"", live ? " class=\"knob\"" : "")
    }

    /// `Sheen`, crossing a live card as it turns on.
    private func sheen(_ rect: CGRect) {
        let (color, alpha) = css(NSColor(Theme.Palette.sheen))
        let band = part("sheen") {
            "<linearGradient id=\"\($0)\"><stop stop-color=\"\(color)\" stop-opacity=\"0\"/><stop offset=\".5\" stop-color=\"\(color)\" stop-opacity=\"\(n(alpha))\"/><stop offset=\"1\" stop-color=\"\(color)\" stop-opacity=\"0\"/></linearGradient>"
        }
        let clip = part("clip \(rect)") {
            "<clipPath id=\"\($0)\"><rect width=\"\(n(rect.width))\" height=\"\(n(rect.height))\" rx=\"\(n(Theme.Radius.inset))\"/></clipPath>"
        }
        body +=
            "<g clip-path=\"url(#\(clip))\"><g transform=\"rotate(\(n(Theme.Motion.sheenAngle)) \(n(rect.midX)) \(n(rect.midY)))\"><svg x=\"\(n(-rect.width))\" y=\"\(n(-rect.height))\" width=\"\(n(rect.width * 3))\" height=\"\(n(rect.height * 3))\"><rect class=\"sheen\" width=\"100%\" height=\"100%\" fill=\"url(#\(band))\"/></svg></g></g>"
    }

    /// `CardGrid`. `delays` makes its cards turn on by themselves.
    func grid(_ cards: [Card], width: CGFloat, y: CGFloat = 0, delays: [Double?] = []) {
        let column = (width - Theme.Space.gap) / 2
        for (index, card) in cards.enumerated() {
            // These open instead of switching on.
            let left = CGFloat(index % 2) * (column + Theme.Space.gap)
            let top = y + CGFloat(index / 2) * (Theme.Size.card + Theme.Space.gap)
            let opens = ["Mirror", "Flashlight"].contains(card.title)
            tile(
                card.glyph, card.title, card.detail, isOn: opens ? nil : card.isOn,
                delay: index < delays.count ? delays[index] : nil, x: left, y: top, width: column)
            if opens {
                glyph(
                    .icon(.expandSimple), x: left + column - Theme.Space.inset - Theme.Size.glyph,
                    y: top + Theme.Space.inset + (Theme.Size.icon - Theme.Size.glyph) / 2, size: Theme.Size.glyph, secondary)
            }
            if card.title == "Mirror" {
                ratio(
                    right: left + column - Theme.Space.inset - Theme.Size.glyph - Theme.Space.cluster,
                    middle: top + Theme.Space.inset + Theme.Size.icon / 2)
            }
        }
    }

    /// `RatioDropdown`
    private func ratio(right: CGFloat, middle: CGFloat) {
        let size = CGSize(width: Theme.Size.ratio, height: Theme.Size.chip), mark = Theme.Size.mark
        let rect = CGRect(x: right - size.width, y: middle - size.height / 2, width: size.width, height: size.height)
        let name = Ratio.auto.rawValue, font = Theme.Typeface.label, label = width(name, font)
        // The arrow counts for a third of its square.
        let start = rect.midX - (label + Theme.Space.tight + mark / 3) / 2
        glass(Theme.Palette.glass, rect: rect, radius: size.height / 2)
        edge(rect, radius: size.height / 2)
        text(name, font, secondary, x: start, middle: middle)
        glyph(
            .icon(.chevronGrabber), x: start + label + Theme.Space.tight - mark / 3, y: middle - mark / 2, size: mark,
            secondary)
    }

    /// Settings, and what they do to the cards.
    func appearance(width: CGFloat) {
        let row = Theme.Size.row + 2 * Theme.Space.compact, inset = Theme.Space.inset, mark = Theme.Size.mark
        let rect = CGRect(x: 0, y: 0, width: width, height: 2 * row + Theme.Size.line)
        card(rect)
        // `DropdownRow`
        for (index, setting) in [("Appearance", "System"), ("Toggle color", "Blue")].enumerated() {
            let top = CGFloat(index) * (row + Theme.Size.line), middle = top + row / 2, font = Theme.Typeface.detail
            if index > 0 { box(CGRect(x: inset, y: top - 1, width: width - inset, height: 1), paint(.separatorColor)) }
            text(setting.0, Theme.Typeface.title, primary, x: inset, middle: middle, weight: 16)
            let end = width - inset - mark
            glyph(.icon(.chevronGrabber), x: end, y: middle - mark / 2, size: mark, secondary)
            text(
                setting.1, font, secondary, x: end - Theme.Space.tight - self.width(setting.1, font), middle: middle,
                weight: dark ? 16 : 0)
        }
        let column = (width - Theme.Space.gap) / 2
        for (index, card) in interface.prefix(2).enumerated() {
            tile(
                card.glyph, card.title, card.detail, isOn: true, x: CGFloat(index) * (column + Theme.Space.gap),
                y: rect.maxY + Theme.Space.gap, width: column, color: .systemBlue)
        }
    }

    // MARK: Themes

    /// The same cards in every theme: side by side, fading out where they stop lining up, or stacked on phones.
    func themes(column: CGFloat, height tall: CGFloat?) {
        let gap = Theme.Space.gap, fade = Theme.Size.footer
        if let tall {
            let wide = 3 * column + 2 * Theme.Space.edge
            let mask = part("themes fade") {
                "<linearGradient id=\"\($0)f\" gradientUnits=\"userSpaceOnUse\" x2=\"0\" y1=\"\(n(tall - fade))\" y2=\"\(n(tall))\"><stop stop-color=\"#fff\"/><stop offset=\"1\" stop-color=\"#fff\" stop-opacity=\"0\"/></linearGradient><mask id=\"\($0)\" maskUnits=\"userSpaceOnUse\" x=\"0\" y=\"0\" width=\"\(n(wide))\" height=\"\(n(tall))\"><rect width=\"\(n(wide))\" height=\"\(n(tall))\" fill=\"url(#\($0)f)\"/></mask>"
            }
            body += "<g mask=\"url(#\(mask))\">"
        }
        var top: CGFloat = 0
        for (index, look) in ReadmeLook.allCases.enumerated() {
            at(tall == nil ? 0 : CGFloat(index) * (column + Theme.Space.edge), top) {
                var y: CGFloat = 0
                func fits(_ height: CGFloat) -> Bool { tall.map { y < $0 } ?? true }
                for (card, meter) in zip(power, activity).prefix(tall == nil ? 1 : 2) {
                    guard fits(0) else { break }
                    y += themed(card, look, y: y, width: column) + gap
                    guard fits(0) else { break }
                    y += themed(meter, look, y: y, width: column) + gap
                }
                if tall == nil { top += y - gap + Theme.Space.section }
            }
        }
        if tall != nil { body += "</g>" }
    }

    static func stackedThemes() -> CGFloat {
        let glass = 2 * Theme.Size.card, mono = Theme.Mono.card + Theme.Flat.row, dot = 2 * Theme.Dot.card
        return glass + mono + dot + 3 * Theme.Space.gap + 2 * Theme.Space.section
    }

    /// `Tile` as each theme lays it out. Gives back its height.
    private func themed(_ card: Card, _ look: ReadmeLook, y: CGFloat, width: CGFloat) -> CGFloat {
        guard look != .glass, case .icon(let icon) = card.glyph else {
            tile(card.glyph, card.title, card.detail, isOn: card.isOn, x: 0, y: y, width: width)
            return Theme.Size.card
        }
        let isDot = look == .dot, tall = isDot ? Theme.Dot.card : Theme.Mono.card, inset = Theme.Space.inset
        let size = isDot ? Theme.Dot.icon : Theme.Size.glyph, color = card.isOn ? primary : secondary
        let switchSize = isDot ? Theme.Dot.toggle : Theme.Mono.toggle
        at(0, y) {
            glass(
                card.isOn ? Theme.Flat.glassOn : Theme.Flat.glass, rect: CGRect(x: 0, y: 0, width: width, height: tall),
                radius: isDot ? Theme.Radius.inset : 0)
            let place = CGRect(
                x: width - inset - switchSize.width, y: inset + (size - switchSize.height) / 2, width: switchSize.width,
                height: switchSize.height)
            if isDot {
                at(inset, inset) {
                    dots(DottedImage(image: icon.image(), side: size).path(in: CGRect(x: 0, y: 0, width: size, height: size)), color)
                }
                dotSwitch(isOn: card.isOn, place)
            } else {
                let id = part("square \(icon.rawValue)") { "<g id=\"\($0)\">\(paths(icon.squareSVG))</g>" }
                body +=
                    "<use href=\"#\(id)\" transform=\"translate(\(n(inset)) \(n(inset))) scale(\((size / 24 * 10_000).rounded() / 10_000))\" \(paint(color))/>"
                squareSwitch(isOn: card.isOn, place)
            }
            let titles = isDot ? Theme.Typeface.title : Theme.Typeface.label
            let details = isDot ? Theme.Typeface.detail : Theme.Typeface.sublabel
            let low = tall - inset - height(details)
            text(
                isDot ? card.title : card.title.uppercased(), titles, primary, x: inset,
                middle: low - Theme.Space.lines - height(titles) / 2, tracking: isDot ? 0 : Theme.Mono.tracking, weight: 16)
            text(card.detail, details, secondary, x: inset, middle: low + height(details) / 2, weight: dark ? 16 : 0)
        }
        return tall
    }

    /// `MeterTile` as each theme lays it out. Gives back its height.
    private func themed(_ meter: Meter, _ look: ReadmeLook, y: CGFloat, width: CGFloat) -> CGFloat {
        let inset = Theme.Space.inset, share = meter.share ?? 0
        switch look {
        case .glass:
            tile(.icon(meter.icon), meter.title, meter.value, isOn: nil, x: 0, y: y, width: width)
            return Theme.Size.card
        case .mono:
            let tall = Theme.Flat.row, value = Theme.Typeface.value
            at(0, y) {
                glass(Theme.Flat.glass, rect: CGRect(x: 0, y: 0, width: width, height: tall), radius: 0)
                glass(Theme.Flat.glassOn, rect: CGRect(x: 0, y: 0, width: width * share, height: tall), radius: 0)
                text(
                    meter.title.uppercased(), Theme.Typeface.label, primary, x: inset, middle: tall / 2,
                    tracking: Theme.Mono.tracking, weight: 16)
                text(
                    meter.short, value, secondary, x: width - inset - self.width(meter.short, value), middle: tall / 2,
                    weight: dark ? 16 : 0)
            }
            return tall
        case .dot:
            let tall = Theme.Dot.card, titles = Theme.Typeface.title, details = Theme.Typeface.detail
            let number = String(meter.short.prefix(while: \.isNumber)), pixel = NSFont(name: "GeistPixel-Circle", size: 32)!
            at(0, y) {
                glass(
                    Theme.Flat.glass, rect: CGRect(x: 0, y: 0, width: width, height: tall), radius: Theme.Radius.inset)
                text(meter.title, titles, secondary, x: inset, middle: inset + height(titles) / 2, weight: 16)
                let bar = CGRect(
                    x: inset, y: tall - inset - Theme.Dot.barHeight, width: width - 2 * inset, height: Theme.Dot.barHeight)
                // The number stands midway between its name and its bar, and its unit on the same line.
                let middle = (inset + height(titles) + bar.minY) / 2, base = middle + pixel.capHeight / 2
                text(number, pixel, primary, x: inset, middle: base - (pixel.ascender + pixel.descender) / 2)
                text(
                    String(meter.short.dropFirst(number.count)), details, secondary,
                    x: inset + self.width(number, pixel) + Theme.Space.tight,
                    middle: base - (details.ascender + details.descender) / 2, weight: dark ? 16 : 0)
                // As many columns as fit, so the dots keep their size on this wider card.
                let columns = Int(bar.width / bar.height * CGFloat(Theme.Dot.barRows)), rows = Theme.Dot.barRows
                let lit = CGFloat(columns) * share
                dots(DotMatrix(columns: columns, rows: rows, lit: lit...CGFloat(columns)).path(in: bar), NSColor(Theme.Dot.off))
                dots(DotMatrix(columns: columns, rows: rows, lit: 0...lit).path(in: bar), primary)
            }
            return tall
        }
    }

    /// `SquareSwitch`
    private func squareSwitch(isOn: Bool, _ rect: CGRect) {
        let knob = Theme.Mono.knob, pad = (rect.height - knob.height) / 2
        if isOn { box(rect, paint(.systemGreen)) } else { glass(Theme.Flat.well, rect: rect, radius: 0) }
        box(
            CGRect(
                x: isOn ? rect.maxX - pad - knob.width : rect.minX + pad, y: rect.minY + pad, width: knob.width,
                height: knob.height), isOn ? "fill=\"#fff\"" : paint(secondary))
    }

    /// `DotSwitch`
    private func dotSwitch(isOn: Bool, _ rect: CGRect) {
        let columns = Theme.Dot.toggleColumns, rows = Theme.Dot.toggleRows, start = CGFloat(isOn ? columns - rows : 0)
        for isRest in [true, false] {
            let color: NSColor =
                switch (isRest, isOn) {
                case (true, true): .systemGreen.withAlphaComponent(Theme.Dot.track)
                case (true, false): NSColor(Theme.Dot.off)
                case (false, true): NSColor(Theme.Dot.knob)
                case (false, false): secondary
                }
            dots(
                DotMatrix(columns: columns, rows: rows, lit: start...start + CGFloat(rows), isRounded: true, isRest: isRest)
                    .path(in: rect), color)
        }
    }

    /// A path made of circles, as points with round ends: a tenth of what their outlines would take.
    private func dots(_ path: Path, _ color: NSColor) {
        var sizes: [CGFloat: String] = [:]
        path.cgPath.applyDots { dot in
            let size = (dot.width * 10).rounded() / 10
            sizes[size, default: ""] += "M\(n(dot.midX)) \(n(dot.midY))h0"
        }
        for (size, points) in sizes.sorted(by: { $0.key < $1.key }) {
            body += "<path d=\"\(points)\" stroke-width=\"\(n(size))\" stroke-linecap=\"round\" \(paint(color, "stroke"))/>"
        }
    }

    /// Section labels, larger than in the app, with the middle one picked up.
    func order(width: CGFloat) {
        let scale: CGFloat = 1.32, pad = Theme.Space.inset
        let tall = Theme.Size.card / 3, label = height(Theme.Typeface.label) * scale
        for (index, name) in [("Power", Icon.batteryFull), ("Tools", .toolbox), ("Interface", .window)].enumerated() {
            let top = CGFloat(index) * tall, isLifted = index == 1
            if isLifted { card(CGRect(x: 0, y: top, width: width, height: tall)) }
            at(pad, top + (tall - label) / 2, scale: scale) {
                _ = section(name.0, name.1, width: (width - 2 * pad) / scale, y: 0, isLifted ? primary : tertiary)
            }
        }
    }

    /// The top of a phone with the web app on it, down to `height`.
    func phone(width: CGFloat, height: CGFloat) {
        let rect = CGRect(x: width / 6, y: 0, width: width * 2 / 3, height: height)
        let bezel = Theme.Space.tight, radius = Theme.Size.control, scale: CGFloat = 0.72
        let clip = part("phone") {
            "<clipPath id=\"\($0)\"><rect width=\"\(n(width))\" height=\"\(n(height))\"/></clipPath>"
        }
        body += "<g clip-path=\"url(#\(clip))\">"
        let frame = CGRect(x: rect.minX, y: 0, width: rect.width, height: height + radius)
        box(frame, radius: radius, dark ? paint(NSColor(white: 0.2, alpha: 1)) : paint(NSColor(white: 0.1, alpha: 1)))
        let screen = frame.insetBy(dx: bezel, dy: bezel)
        box(screen, radius: radius - bezel, dark ? paint(.black) : paint(hex(0xF1F1F3)))
        let edge = Theme.Space.edge, wide = screen.width / scale
        at(screen.minX, screen.minY, scale: scale) {
            let middle = edge + Theme.Size.control / 2
            glyph(.icon(.logo), x: edge, y: middle - Theme.Size.icon / 2, size: Theme.Size.icon, primary)
            text(
                "Console", Theme.Typeface.title, primary, x: edge + Theme.Size.icon + Theme.Space.compact, middle: middle,
                weight: 16)
            let stim = power[1]
            tile(
                stim.glyph, stim.title, stim.detail, isOn: true, delay: 4, x: edge, y: edge + Theme.Size.control + Theme.Space.inset,
                width: wide - 2 * edge)
        }
        body += "</g>"
    }

    /// `RankingRows` on a `RowCard`.
    func rows(_ entries: [Entry], width: CGFloat) {
        let row = Theme.Size.row + 2 * Theme.Space.compact, inset = Theme.Space.inset
        let rect = CGRect(
            x: 0, y: 0, width: width, height: CGFloat(entries.count) * (row + Theme.Size.line) - Theme.Size.line)
        card(rect)
        let start = inset + Theme.Size.icon + Theme.Space.compact, value = Theme.Typeface.value
        for (index, entry) in entries.enumerated() {
            let top = CGFloat(index) * (row + Theme.Size.line), middle = top + row / 2
            if index > 0 {
                box(CGRect(x: start, y: top - 1, width: width - start, height: 1), paint(.separatorColor))
            }
            glyph(.icon(entry.icon), x: inset, y: middle - Theme.Size.icon / 2, size: Theme.Size.icon, secondary)
            let titles = Theme.Typeface.title, details = Theme.Typeface.detail
            // With a detail, the two lines are centered together.
            let shift = entry.detail == nil ? 0 : (Theme.Space.lines + height(details)) / 2
            text(entry.title, titles, primary, x: start, middle: middle - shift, weight: 16)
            if let detail = entry.detail {
                text(
                    detail, details, secondary, x: start, middle: middle + (Theme.Space.lines + height(titles)) / 2,
                    weight: dark ? 16 : 0)
            }
            text(
                entry.value, value, secondary, x: width - inset - self.width(entry.value, value), middle: middle,
                weight: dark ? 16 : 0)
        }
    }

    /// The whole panel, as tall as it gets, with what's past the end fading out.
    func panel() {
        let size = CGRect(x: 0, y: 0, width: Theme.Size.panel, height: Theme.Size.panelMaxHeight)
        let inside = Theme.Size.panel - 2 * Theme.Space.edge
        // Nothing's behind it to blur, so it takes its tile's tone.
        box(size, radius: Theme.Radius.panel, dark ? paint(NSColor(white: 1, alpha: 0.04)) : paint(hex(0xF1F1F3)))
        if !dark { glass(Theme.Palette.panel, rect: size, radius: Theme.Radius.panel) }
        edge(size, radius: Theme.Radius.panel)

        let middle = Theme.Space.edge + Theme.Size.control / 2
        glyph(.icon(.logo), x: Theme.Space.edge, y: middle - Theme.Size.icon / 2, size: Theme.Size.icon, primary)
        text(
            "Console", Theme.Typeface.title, primary, x: Theme.Space.edge + Theme.Size.icon + Theme.Space.compact,
            middle: middle, weight: 16)
        let button = CGRect(
            x: size.width - Theme.Space.edge - Theme.Size.control, y: Theme.Space.edge, width: Theme.Size.control,
            height: Theme.Size.control)
        glass(Theme.Palette.glassOn, rect: button, radius: button.width / 2)
        edge(button, radius: button.width / 2)
        glyph(
            .icon(.settingsSliderHor), x: button.midX - Theme.Size.glyph / 2, y: middle - Theme.Size.glyph / 2,
            size: Theme.Size.glyph, primary)

        // `BottomFade`, from the top down.
        let stops = stride(from: 0, through: 1, by: 0.125).map {
            "<stop offset=\"\($0)\" stop-color=\"#fff\" stop-opacity=\"\(n(BottomFade.opacity(at: 1 - $0)))\"/>"
        }.joined()
        let fade = part("fade") {
            "<linearGradient id=\"\($0)f\" gradientUnits=\"userSpaceOnUse\" x2=\"0\" y1=\"\(n(size.height - Theme.Size.footer))\" y2=\"\(n(size.height))\">\(stops)</linearGradient><mask id=\"\($0)\" maskUnits=\"userSpaceOnUse\" x=\"0\" y=\"0\" width=\"\(n(size.width))\" height=\"\(n(size.height))\"><rect width=\"\(n(size.width))\" height=\"\(n(size.height))\" fill=\"url(#\($0)f)\"/></mask>"
        }
        fit = Theme.Size.panel / inside
        body += "<g mask=\"url(#\(fade))\">"
        at(Theme.Space.edge, 0) {
            var y = Theme.Size.header
            for (name, icon, cards) in [
                ("Power", Icon.batteryFull, power), ("Tools", .toolbox, tools), ("Interface", .window, interface),
            ] {
                y = section(name, icon, width: inside, y: y)
                grid(cards, width: inside, y: y)
                let rows = CGFloat((cards.count + 1) / 2)
                y += rows * (Theme.Size.card + Theme.Space.gap) - Theme.Space.gap + Theme.Space.section
            }
            y = section("Activity", .analytics, width: inside, y: y)
            readings(activity, width: inside, y: y)
        }
        body += "</g>"
        fit = 1
    }

    /// Readings side by side, as Glass draws them.
    private func readings(_ meters: [Meter], width: CGFloat, y: CGFloat = 0) {
        let column = (width - Theme.Space.gap) / 2
        for (index, meter) in meters.enumerated() {
            tile(
                .icon(meter.icon), meter.title, meter.value, isOn: nil,
                x: CGFloat(index) * (column + Theme.Space.gap), y: y, width: column)
        }
    }

    /// `SectionHeading`. Gives back where its cards start.
    private func section(_ name: String, _ icon: Icon, width: CGFloat, y: CGFloat, _ color: NSColor? = nil) -> CGFloat {
        let color = color ?? tertiary
        let font = Theme.Typeface.label, tracking = Theme.Typeface.labelTracking, tall = height(font)
        let start = Theme.Size.labelIcon + Theme.Space.tight, title = name.uppercased()
        glyph(.icon(icon), x: 0, y: y + (tall - Theme.Size.labelIcon) / 2, size: Theme.Size.labelIcon, color)
        text(title, font, color, x: start, middle: y + tall / 2, tracking: tracking, weight: 16)
        let end = start + self.width(title, font, tracking: tracking) + Theme.Space.compact
        let handle = width - Theme.Size.mark
        box(
            CGRect(
                x: end, y: y + (tall / 2).rounded(.down), width: handle - Theme.Space.compact - end, height: 1),
            paint(.separatorColor))
        glyph(.icon(.dragHandle), x: handle, y: y + (tall - Theme.Size.mark) / 2, size: Theme.Size.mark, color)
        return y + tall + Theme.Space.compact
    }

    // MARK: The page

    private func geist(_ size: CGFloat, _ weight: Int) -> NSFont {
        Theme.Typeface.geist("Geist", size: size, weight: weight)
    }

    /// The logo beside the name, over the headline. It's 64% of the README's width and the button 36%, side by side,
    /// and the space below them is part of both.
    func headline(phone: Bool) -> CGSize {
        let (top, logo, size, gap): (CGFloat, CGFloat, CGFloat, CGFloat) = phone ? (8, 40, 20, 28) : (24, 48, 24, 40)
        // The logo has an eighth of its square empty on each side.
        glyph(.icon(.logo), x: -logo / 8, y: top, size: logo, heading)
        text(
            "Console", geist(size, 600), heading, x: phone ? 39 : 48, middle: top + logo / 2,
            tracking: -0.025 * size)
        let lines = phone ? ["A tiny control", "panel for", "your Mac"] : ["A tiny control panel", "for your Mac"]
        let (font, tall): (CGFloat, CGFloat) = phone ? (28, 32) : (48, 52)
        for (index, line) in lines.enumerated() {
            text(
                line, geist(font, 600), heading, x: 0, middle: top + logo + gap + (CGFloat(index) + 0.5) * tall,
                tracking: -0.04 * font)
        }
        return CGSize(
            width: phone ? 218 : 496, height: top + logo + gap + CGFloat(lines.count) * tall + (phone ? 24 : 32))
    }

    func download(phone: Bool) -> CGSize {
        let edge: CGFloat = phone ? 122 : 280, tall: CGFloat = phone ? 40 : 48, size: CGFloat = phone ? 15 : 16
        let label = phone ? "Download" : "Download for macOS", font = geist(size, 600)
        let wide = width(label, font, tracking: -0.01 * size) + (phone ? 40 : 56)
        box(CGRect(x: edge - wide, y: 0, width: wide, height: tall), radius: tall / 2, paint(heading))
        text(
            label, font, dark ? hex(0x111111) : .white, x: edge - wide + (phone ? 20 : 28), middle: tall / 2,
            tracking: -0.01 * size)
        let needs = phone ? "M1 & macOS 26+" : "Requires M1 or later and macOS 26+", small = geist(phone ? 12 : 14, 400)
        text(needs, small, quiet, x: edge - width(needs, small), middle: tall + (phone ? 16 : 22))
        return CGSize(width: edge, height: phone ? 88 : 112)
    }

    /// Every tile, laid out in a grid, or stacked on phones.
    func features(phone: Bool) -> CGSize {
        let gap: CGFloat = phone ? 12 : 16, pad: CGFloat = phone ? 20 : 28, width: CGFloat = phone ? 340 : 774
        let half = phone ? width : (width - gap) / 2, third = phone ? width : (width - 2 * gap) / 3
        let inside = half - 2 * pad, cards = Theme.Size.panel - 2 * Theme.Space.edge, copy: CGFloat = 56
        let step = Theme.Size.card + Theme.Space.gap, list = 4 * (Theme.Size.row + 2 * Theme.Space.compact + 1) - 1

        // Under its words and across the whole tile, at the scale of the others.
        let across = phone ? cards : cards * (width - 2 * pad) / inside
        let themes = CGSize(width: across, height: phone ? Self.stackedThemes() : 248)

        // What's in each big tile: how wide and tall it is in the app, and how to draw it.
        let shows: [(title: String, detail: String, size: CGSize, draw: () -> Void)] = [
            (
                "Lives in your menu bar", "Everything on one small panel",
                CGSize(width: Theme.Size.panel, height: Theme.Size.panelMaxHeight), { self.panel() }
            ),
            (
                "Keep it awake", "Even with the lid closed", CGSize(width: cards, height: Theme.Size.card),
                { self.grid(power, width: cards, delays: [0]) }
            ),
            (
                "Free up space", "See what’s taking it up, then clear it", CGSize(width: cards, height: list),
                { self.rows(junk, width: cards) }
            ),
            (
                "Clear the screen", "Hide Dock, menu bar and desktop icons",
                CGSize(width: cards, height: 2 * step - Theme.Space.gap),
                { self.grid(Array(interface.prefix(4)), width: cards, delays: [2, 2.4, 2.8, 3.2]) }
            ),
            (
                "Tools", "Quick mirror & flashlight", CGSize(width: cards, height: Theme.Size.card),
                { self.grid(tools, width: cards) }
            ),
            (
                "Reorder sections", "Drag them into any order", CGSize(width: cards, height: Theme.Size.card),
                { self.order(width: cards) }
            ),
            (
                "Themes", "Glass, Mono & Dot", themes,
                {
                    self.themes(
                        column: phone ? cards : (across - 2 * Theme.Space.edge) / 3, height: phone ? nil : themes.height)
                }
            ),
            (
                "Appearance", "Dark mode & toggle colors", CGSize(width: cards, height: 97 + step),
                { self.appearance(width: cards) }
            ),
            (
                "Open ports", "Peek at what’s running, then kill it", CGSize(width: cards, height: list),
                { self.rows(ports, width: cards) }
            ),
            (
                "Phone control", "Turn off Stim+ with the lid closed", CGSize(width: cards, height: Theme.Size.card),
                { self.phone(width: cards, height: Theme.Size.card + pad * cards / inside) }
            ),
            (
                "AI usage", "Claude & Codex plan limits", CGSize(width: cards, height: Theme.Size.card),
                { self.readings(usage, width: cards) }
            ),
        ]
        let frames = [
            CGRect(x: 0, y: 0, width: half, height: 612), CGRect(x: half + gap, y: 0, width: half, height: 252),
            CGRect(x: half + gap, y: 268, width: half, height: 344), CGRect(x: 0, y: 628, width: width, height: 270),
            CGRect(x: 0, y: 914, width: half, height: 252), CGRect(x: half + gap, y: 914, width: half, height: 252),
            CGRect(x: 0, y: 1182, width: width, height: 384),
            CGRect(x: 0, y: 1582, width: half, height: 344), CGRect(x: half + gap, y: 1582, width: half, height: 344),
            CGRect(x: 0, y: 1942, width: half, height: 252), CGRect(x: half + gap, y: 1942, width: half, height: 252),
        ]
        var y: CGFloat = 0
        for (show, frame) in zip(shows, frames) {
            let isAcross = show.size.width > Theme.Size.panel, room = isAcross ? width - 2 * pad : inside
            let scale = room / show.size.width, tall = show.size.height * scale
            let tile = phone ? CGRect(x: 0, y: y, width: width, height: 2 * pad + copy + pad + tall) : frame
            let isRow = !phone && tile.width == width && !isAcross
            surface(tile)
            words(
                show.title, show.detail, large: true, x: tile.minX + pad,
                y: isRow ? tile.midY - copy / 2 : tile.minY + pad)
            at(tile.maxX - pad - room, isRow ? tile.midY - tall / 2 : tile.maxY - pad - tall, scale: scale) {
                show.draw()
            }
            y = tile.maxY + gap
        }
        let notes = [
            ("Open source", "Read it, or build it"), ("Private", "No account or tracking"),
            ("Native", "Built with Swift"),
        ]
        for (index, note) in notes.enumerated() {
            let place = CGFloat(index)
            let tile = CGRect(
                x: phone ? 0 : place * (third + gap), y: y + (phone ? place * (2 * pad + 48 + gap) : 0), width: third,
                height: 2 * pad + 48)
            surface(tile)
            words(note.0, note.1, large: false, x: tile.minX + pad, y: tile.minY + pad)
        }
        return CGSize(width: width, height: y + (phone ? 3 * (2 * pad + 48) + 2 * gap : 2 * pad + 48))
    }

    private func surface(_ rect: CGRect) {
        box(rect, radius: 20, dark ? paint(NSColor(white: 1, alpha: 0.04)) : paint(hex(0xF5F5F7)))
        border(rect, radius: 20, paint(NSColor(white: dark ? 1 : 0, alpha: dark ? 0.08 : 0.05), "stroke"))
        body += "\n"
    }

    private func words(_ title: String, _ detail: String, large: Bool, x: CGFloat, y: CGFloat) {
        let size: CGFloat = large ? 24 : 18, line: CGFloat = large ? 28 : 24, small: CGFloat = large ? 16 : 14
        text(title, geist(size, 600), heading, x: x, middle: y + line / 2, tracking: (large ? -0.025 : -0.015) * size)
        text(
            detail, geist(small, 400), quiet, x: x, middle: y + line + 4 + (large ? 12 : 10),
            tracking: large ? -0.01 * small : 0)
    }
}

let fonts = URL(filePath: CommandLine.arguments[1]), output = URL(filePath: CommandLine.arguments[2])
for font in ["Geist", "GeistMono", "GeistPixel"] {
    CTFontManagerRegisterFontsForURL(fonts.appending(path: "\(font).ttf") as CFURL, .process, nil)
}
let pictures: [(String, (Picture, Bool) -> CGSize)] = [
    ("headline", { $0.headline(phone: $1) }), ("download", { $0.download(phone: $1) }),
    ("features", { $0.features(phone: $1) }),
]
for dark in [true, false] {
    for phone in [false, true] {
        for (name, draw) in pictures {
            let picture = Picture(dark: dark), size = draw(picture, phone)
            try picture.save(name + (phone ? "-phone" : ""), width: size.width, height: size.height, to: output)
        }
    }
}
