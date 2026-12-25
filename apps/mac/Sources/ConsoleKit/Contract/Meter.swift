/// One live reading in plain units, such as "31/64 GB used" or "23%", drawn as a card with its icon, or as a bar.
public struct Meter: Identifiable {
    public let icon: Icon
    public let title: String
    public let value: String
    /// The value where there's less room, such as "31/64 GB".
    public let short: String
    /// How full it is, from 0 to 1. Nil for one that isn't part of a whole.
    public let share: Double?
    public var id: String { title }

    public init(icon: Icon, title: String, value: String, short: String? = nil, share: Double? = nil) {
        self.icon = icon
        self.title = title
        self.value = value
        self.short = short ?? value
        self.share = share
    }
}
