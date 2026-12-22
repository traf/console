/// A short read-only list, largest first, such as the apps using the most memory.
public struct Ranking: Identifiable {
    public let title: String
    /// Rows to reserve, so the list keeps its height while the first entries load.
    public let length: Int
    public let entries: [Entry]
    public var id: String { title }

    public init(title: String, length: Int, entries: [Entry]) {
        self.title = title
        self.length = length
        self.entries = Array(entries.prefix(length))
    }

    public struct Entry: Identifiable {
        public let id: String
        public let glyph: Glyph
        public let title: String
        public let detail: String?
        public let value: String
        /// What this is, in a few plain sentences, behind an info icon beside the title.
        public let info: String?
        /// Offered on hover in place of the value, such as quitting the app.
        public let action: Action?
        /// The action is under way; the row shows that instead of offering it again.
        public let isBusy: Bool
        /// What it's made of. The row then opens a page with this list, to go through one by one.
        public let items: Ranking?

        public init(
            id: String, glyph: Glyph, title: String, detail: String? = nil, value: String, info: String? = nil,
            action: Action? = nil, isBusy: Bool = false, items: Ranking? = nil
        ) {
            self.id = id
            self.glyph = glyph
            self.title = title
            self.detail = detail
            self.value = value
            self.info = info
            self.action = action
            self.isBusy = isBusy
            self.items = items
        }
    }
}
