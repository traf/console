import Foundation

/// The shape live video opens in. Auto takes the panel's; the others are as small as covers it.
public enum Ratio: String, CaseIterable, Sendable {
    case auto = "Auto"
    case story = "9:16"
    case portrait = "3:4"
    case square = "1:1"
    case standard = "4:3"
    /// What cameras see, so nothing is cut off.
    case wide = "16:9"

    /// Its width for a height of one. None for Auto.
    public var value: CGFloat? {
        switch self {
        case .auto: nil
        case .story: 9 / 16
        case .portrait: 3 / 4
        case .square: 1
        case .standard: 4 / 3
        case .wide: 16 / 9
        }
    }
}
