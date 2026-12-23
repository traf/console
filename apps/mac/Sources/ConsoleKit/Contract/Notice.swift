/// A line of status or a problem under a utility's cards, with an optional fix.
public struct Notice: Identifiable {
    public let text: String
    public let fix: Action?
    public var id: String { text }

    public init(_ text: String, fix: Action? = nil) {
        self.text = text
        self.fix = fix
    }
}
