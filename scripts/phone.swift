// Draws the phone's Home Screen icon from the Mac app's: its dark colors to every edge, since phones cut the corners.
import AppKit

let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let logo = NSImage(contentsOf: root.appending(path: "apps/mac/Resources/Console.icon/Assets/logo.svg"))!

for side in [180, 192, 512] {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
        isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let square = CGRect(x: 0, y: 0, width: side, height: side)
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    // The logo first, turned white, then the background under it.
    logo.draw(in: square)
    NSColor.white.set()
    square.fill(using: .sourceIn)
    NSGraphicsContext.current?.compositingOperation = .destinationOver
    let colors = [NSColor(white: 0.18, alpha: 1).cgColor, NSColor(white: 0.04, alpha: 1).cgColor] as CFArray
    let gradient = CGGradient(colorsSpace: nil, colors: colors, locations: nil)!
    NSGraphicsContext.current!.cgContext.drawLinearGradient(
        gradient, start: CGPoint(x: 0, y: side), end: .zero, options: [])
    let file = root.appending(path: "apps/phone/web/icons/\(side).png")
    try bitmap.representation(using: .png, properties: [:])!.write(to: file)
}
