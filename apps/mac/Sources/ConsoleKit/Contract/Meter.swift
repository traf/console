/// One live reading in plain units, such as "31/64 GB used" or "23%", drawn as a card with its icon.
public struct Meter: Identifiable {
    public let icon: Icon
    public let title: String
    public let value: String
    public var id: String { title }

    public init(icon: Icon, title: String, value: String) {
        self.icon = icon
        self.title = title
        self.value = value
    }
}
