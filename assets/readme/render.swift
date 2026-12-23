import AppKit
import ConsoleKit
import SwiftUI
import WebKit

// Everything here is made up. Never put a real Mac's numbers, apps or files in the README.

@MainActor final class Demo: Utility {
    let name: String, icon: Icon
    let cards: [Card], meters: [Meter]
    let rankings: [Ranking] = []
    init(_ name: String, _ icon: Icon, cards: [Card] = [], meters: [Meter] = []) {
        (self.name, self.icon, self.cards, self.meters) = (name, icon, cards, meters)
    }
}

let folder = URL(filePath: CommandLine.arguments[1])
let fonts = URL(filePath: CommandLine.arguments[2])
let output = URL(filePath: CommandLine.arguments[3])

let overrideIcon = Bundle(
    path: "/System/Library/PrivateFrameworks/UniversalAccess.framework/Versions/A/Resources/AXVisualSupportAgent.app")?
    .image(forResource: "autonomous-control")

let power = Demo(
    "Power", .batteryFull,
    cards: [
        Card(icon: .zap, title: "Stim", detail: "Display stays awake", isOn: true) {},
        Card(icon: .lightning, title: "Stim+", detail: "Awake with lid closed", isOn: false) {},
    ])
let interface = Demo(
    "Interface", .window,
    cards: [
        Card(icon: .layoutBottom, title: "Hide Dock", detail: "Hover edge to show", isOn: true) {},
        Card(icon: .layoutTop, title: "Hide menu bar", detail: "Move cursor up to show", isOn: false) {},
        Card(icon: .wallpaper, title: "Hide desktop items", detail: "Icons & widgets", isOn: false) {},
        Card(
            glyph: overrideIcon.map(Glyph.image) ?? .icon(.eyeSlash), title: "Hide override icon",
            detail: "Protection Override", isOn: true
        ) {},
    ])
let activity = Demo(
    "Activity", .analytics,
    meters: [
        Meter(icon: .chip, title: "Memory", value: "18 of 32 GB"), Meter(icon: .processor, title: "CPU", value: "12%"),
    ])
let junk = Ranking(
    title: "Clear", length: 4,
    entries: [
        .init(id: "builds", glyph: .icon(.hammer), title: "Build files", value: "11.8 GB"),
        .init(id: "simulators", glyph: .icon(.phone), title: "Simulators", value: "6.4 GB"),
        .init(id: "packages", glyph: .icon(.package), title: "Package downloads", value: "3.7 GB"),
        .init(id: "caches", glyph: .icon(.apps), title: "App caches", value: "2.2 GB"),
    ])

/// The green switch, which AppKit only draws in the active window.
struct OnSwitch: View {
    var body: some View {
        Capsule().fill(Theme.Palette.switchOn).frame(width: 36, height: 16)
            .overlay(alignment: .trailing) {
                Capsule().fill(.white).frame(width: 21, height: 13).padding(.trailing, 1.5)
            }
    }
}

final class KeyWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var canBecomeKey: Bool { true }
}

@MainActor func window(_ view: NSView, _ size: NSSize) -> NSWindow {
    let window = KeyWindow(
        contentRect: NSRect(origin: NSPoint(x: -4000, y: 0), size: size), styleMask: .borderless, backing: .buffered,
        defer: false)
    window.isOpaque = false
    window.backgroundColor = .clear
    window.contentView = view
    window.orderFrontRegardless()
    return window
}

@MainActor func save(_ image: NSBitmapImageRep, to url: URL) throws {
    try image.representation(using: .png, properties: [:])!.write(to: url)
}

/// Draws one of the app's views at three times its size. Leave `height` out to fit it.
@MainActor func draw(
    _ name: String, dark: Bool, width: CGFloat = 328, height: CGFloat? = nil, _ view: some View
)
    async throws
{
    let look = NSAppearance(named: dark ? .darkAqua : .aqua)!
    NSApp.appearance = look
    let greys =
        dark ? (Color.white, Color(white: 0.56), Color(white: 0.36)) : (.black, Color(white: 0.42), Color(white: 0.6))
    let host = NSHostingView(
        rootView: view.foregroundStyle(greys.0, greys.1, greys.2).frame(width: width, height: height, alignment: .top))
    let size = NSSize(width: width, height: height ?? host.fittingSize.height)
    let window = window(host, size)
    window.appearance = look
    try await Task.sleep(for: .seconds(1))
    let image = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width * 3), pixelsHigh: Int(size.height * 3), bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
        bitsPerPixel: 0)!
    image.size = size
    look.performAsCurrentDrawingAppearance { host.cacheDisplay(in: host.bounds, to: image) }
    try save(image, to: folder.appending(path: "build/cards/\(name)-\(dark ? "dark" : "light").png"))
    window.orderOut(nil)
}

/// Lays the page out and saves each `<section>` as its own picture, on a clear background.
@MainActor func photograph(dark: Bool, phone: Bool) async throws {
    let theme = dark ? "dark" : "light"
    let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 1200, height: 4800))
    web.setValue(false, forKey: "drawsBackground")
    let window = window(web, web.frame.size)
    let page = folder.appending(path: "page.html")
    web.loadFileURL(
        page.appending(queryItems: [.init(name: "look", value: "\(theme) \(phone ? "phone" : "desktop")")]),
        allowingReadAccessTo: folder.deletingLastPathComponent().deletingLastPathComponent())
    repeat { try await Task.sleep(for: .milliseconds(200)) } while web.isLoading
    try await Task.sleep(for: .milliseconds(600))
    let sections =
        "[...document.querySelectorAll('section')].map(s => { const r = s.getBoundingClientRect(); return [s.id, r.x, r.y, r.width, r.height] })"
    for section in try await web.evaluateJavaScript(sections) as! [[Any]] {
        let edges = section.dropFirst().map { ($0 as! NSNumber).doubleValue }
        let shot = WKSnapshotConfiguration()
        shot.rect = NSRect(x: edges[0], y: edges[1], width: edges[2], height: edges[3])
        let image = NSBitmapImageRep(data: try await web.takeSnapshot(configuration: shot).tiffRepresentation!)!
        let name = "\(section[0])\(phone ? "-phone" : "")-\(theme).png"
        try save(image, to: output.appending(path: name))
        print(name, image.pixelsWide, image.pixelsHigh)
    }
    window.orderOut(nil)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
for font in ["Geist", "GeistMono"] {
    CTFontManagerRegisterFontsForURL(fonts.appending(path: "\(font).ttf") as CFURL, .process, nil)
}
Task { @MainActor in
    do {
        for dark in [true, false] {
            let updater = Updater(host: .init(isIdle: { false }, resumption: { [] }, quit: { false }))
            let root = Root(
                utilities: [power, interface, activity], login: Login(), updater: updater, guide: Guide())
            try await draw("panel", dark: dark, width: Theme.Size.panel, height: Theme.Size.panelMaxHeight, root)
            try await draw("awake", dark: dark, CardGrid { ForEach(power.cards) { CardTile(card: $0) } })
            try await draw("screen", dark: dark, CardGrid { ForEach(interface.cards) { CardTile(card: $0) } })
            try await draw("space", dark: dark, RowCard { RankingRows(ranking: junk) })
        }
        for dark in [true, false] { for phone in [false, true] { try await photograph(dark: dark, phone: phone) } }
        exit(0)
    } catch {
        print(error)
        exit(1)
    }
}
app.run()
