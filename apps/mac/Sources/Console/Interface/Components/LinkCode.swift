import ConsoleKit
import CoreImage.CIFilterBuiltins
import SwiftUI

/// The code to scan, beside the panel, and every linked phone, which can be unlinked. The code works once and for a few
/// minutes, and only while it's up.
struct LinkCode: View {
    let phone: Phone

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: Theme.Space.compact) {
                Text(PhoneButton.purpose).font(Theme.Typeface.title).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                ActionButton(title: "Close", icon: .crossMedium, isQuiet: true, action: phone.hideCode).fixedSize()
            }
            .frame(width: Theme.Size.code)
            .padding(Theme.Space.inset)
            VStack(spacing: Theme.Space.gap) {
                if phone.code != nil || phone.error == nil {
                    // Before that, scanning it leads nowhere.
                    QRCode(address: phone.isConnected ? phone.code?.absoluteString : nil).square(Theme.Size.code)
                }
                if let error = phone.error { NoticeRow(notice: Notice(error)) }
                if !phone.phones.isEmpty { RowCard { RankingRows(ranking: linked) } }
            }
            .frame(width: Theme.Size.code)
            .padding([.horizontal, .bottom], Theme.Space.inset)
        }
        .fixedSize()
        .background(PopoverSurface())
        .pickedLook()
        .accessibilityElement(children: .contain)
    }

    private var linked: Ranking {
        let entries = phone.phones.reversed().map { each in
            Ranking.Entry(
                id: each.id.uuidString, glyph: .icon(.phone), title: each.kind.rawValue,
                value: phone.present.contains(each.id)
                    ? "Connected" : each.linked.formatted(.dateTime.month(.abbreviated).day()),
                action: Action("Unlink") { phone.unlink(each.id) })
        }
        return Ranking(title: "Linked phones", length: entries.count, entries: entries)
    }
}

/// A QR code, drawn square by square so it's sharp at any size.
private struct QRCode: View {
    /// Blank until it's there.
    let address: String?
    @Environment(\.look) private var look

    var body: some View {
        let grid = address.map(Self.grid) ?? []
        Theme.Palette.codePaper
            .overlay { Squares(grid: grid).fill(Theme.Palette.code) }
            .clipShape(look.card)
            .accessibilityLabel("Code to link your phone")
            .accessibilityAddTraits(.isImage)
    }

    private struct Squares: Shape {
        let grid: [[Bool]]

        func path(in rect: CGRect) -> Path {
            let side = rect.width / CGFloat(max(grid.count + 2 * Theme.Size.codeMargin, 1))
            return Path { path in
                for (y, row) in grid.enumerated() {
                    for (x, isDark) in row.enumerated() where isDark {
                        path.addRect(
                            CGRect(
                                x: CGFloat(x + Theme.Size.codeMargin) * side,
                                y: CGFloat(y + Theme.Size.codeMargin) * side, width: side, height: side))
                    }
                }
            }
        }
    }

    /// One pixel for each square, without the margin macOS adds.
    private static func grid(_ text: String) -> [[Bool]] {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let image = filter.outputImage else { return [] }
        let size = Int(image.extent.width)
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        CIContext(options: [.workingColorSpace: NSNull()]).render(
            image, toBitmap: &pixels, rowBytes: size * 4, bounds: image.extent, format: .RGBA8, colorSpace: nil)
        let rows = (0..<size).map { y in (0..<size).map { pixels[(y * size + $0) * 4] < 128 } }
        return rows.filter { $0.contains(true) }.map { row in
            Array(
                row[
                    (rows.compactMap { $0.firstIndex(of: true) }.min() ?? 0)...(rows.compactMap {
                        $0.lastIndex(of: true)
                    }.max() ?? 0)])
        }
    }
}
