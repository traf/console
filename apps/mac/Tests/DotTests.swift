import ConsoleKit
import CoreGraphics
import Testing

@testable import Console
@testable import ConsoleKit

@MainActor
struct DotTests {
    @Test(arguments: [
        ("64/128 GB used", "64/128 GB", "64", "/128 GB", "used"),
        ("1.2 TB free", nil, "1.2", "TB free", ""),
        ("12%", nil, "12", "%", ""),
        ("646 MB to clean", "646 MB", "646", "MB", "to clean"),
        ("Clean", nil, "", "Clean", ""),
        ("…", nil, "", "…", ""),
    ])
    func onlyTheNumberIsLarge(value: String, short: String?, number: String, unit: String, rest: String) {
        let meter = DotMeter(meter: Meter(icon: .chip, title: "Reading", value: value, short: short))
        #expect(meter.number == number)
        #expect(meter.unit == unit)
        #expect(meter.rest == rest)
    }

    @Test func everyIconHasDotsInsideItsPlace() {
        let place = CGRect(x: 0, y: 0, width: 24, height: 24)
        for icon in [Icon.logo, .zap, .menu, .eyeSlash, .apps, .console] {
            let dots = DottedImage(image: icon.image(), side: 24).path(in: place)
            #expect(!dots.isEmpty, "\(icon)")
            #expect(place.contains(dots.boundingRect), "\(icon)")
        }
    }

    @Test func aBarLightsOnlyItsShare() {
        let place = CGRect(x: 0, y: 0, width: 100, height: 10)
        #expect(DotMatrix(columns: 10, rows: 1, lit: 0...0).path(in: place).isEmpty)
        #expect(DotMatrix(columns: 10, rows: 1, lit: 0...5).path(in: place).boundingRect.maxX < 50)
        #expect(DotMatrix(columns: 10, rows: 1, lit: 0...10).path(in: place).boundingRect.maxX > 90)
    }

    @Test(arguments: [CGFloat(0), 2.4, 5])
    func aSwitchsKnobIsRoundAndItsTrackIsTheRest(start: CGFloat) {
        let place = CGRect(x: 0, y: 0, width: 90, height: 40)
        func dots(isRest: Bool) -> DotMatrix {
            DotMatrix(columns: 9, rows: 4, lit: start...start + 4, isRounded: true, isRest: isRest)
        }
        let knob = dots(isRest: false).path(in: place), track = dots(isRest: true).path(in: place)
        let centers = (0..<9).flatMap { x in (0..<4).map { CGPoint(x: x * 10 + 5, y: $0 * 10 + 5) } }
        #expect(centers.filter { knob.contains($0) }.count == 12)
        #expect(centers.filter { track.contains($0) }.count == 32 - 12)
        #expect(!centers.contains { knob.contains($0) && track.contains($0) })
    }
}
