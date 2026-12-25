import AppKit
import SwiftUI

/// Artwork as a grid of dots, like halftone print: the more of a dot's place the artwork covers, the larger the dot, so
/// fine lines survive.
struct DottedImage: Shape {
    /// Any smaller and it's no longer recognizable.
    static let smallest: CGFloat = 18
    /// From one dot to the next: three pixels on a Retina display.
    private static let pitch: CGFloat = 1.5
    /// A full dot's radius, as a share of its place.
    private static let radius: CGFloat = 0.46
    /// Less of its place covered than this, and there's no dot.
    private static let least: CGFloat = 0.12
    /// Pixels read across each dot's place.
    private static let detail = 8

    private let columns: Int
    /// How much of each place is covered, row by row from the top.
    private let coverage: [CGFloat]

    init(image: NSImage, side: CGFloat) {
        columns = Int((side / Self.pitch).rounded())
        coverage = Self.coverage(of: image, columns: columns)
    }

    func path(in rect: CGRect) -> Path {
        let place = min(rect.width, rect.height) / CGFloat(columns)
        return Path { path in
            for (index, share) in coverage.enumerated() where share > Self.least {
                let radius = Self.radius * share.squareRoot() * place
                let center = CGPoint(
                    x: rect.minX + (CGFloat(index % columns) + 0.5) * place,
                    y: rect.minY + (CGFloat(index / columns) + 0.5) * place)
                path.addEllipse(
                    in: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
            }
        }
    }

    private static func coverage(of image: NSImage, columns: Int) -> [CGFloat] {
        let pixels = columns * detail
        guard
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 4 * pixels, bitsPerPixel: 32),
            let context = NSGraphicsContext(bitmapImageRep: bitmap), let data = bitmap.bitmapData,
            image.size.width > 0, image.size.height > 0
        else { return [] }
        let scale = CGFloat(pixels) / max(image.size.width, image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        image.draw(
            in: CGRect(
                x: (CGFloat(pixels) - size.width) / 2, y: (CGFloat(pixels) - size.height) / 2, width: size.width,
                height: size.height))
        NSGraphicsContext.restoreGraphicsState()
        return (0..<columns * columns).map { index in
            var sum = 0
            for y in 0..<detail {
                for x in 0..<detail {
                    let row = index / columns * detail + y
                    let column = index % columns * detail + x
                    sum += Int(data[4 * (row * pixels + column) + 3])
                }
            }
            return CGFloat(sum) / CGFloat(255 * detail * detail)
        }
    }
}
