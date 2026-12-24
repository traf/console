/// A short read-only list, largest first, such as the apps using the most memory.
public struct Ranking: Identifiable {
    public let title: String
    /// Rows to reserve, so the list keeps its height while the first entries load.
    public let length: Int
    /// Everything there is, not the top few. It's as long as its entries, and one that's gone takes its row with it.
    public let isWhole: Bool
    public let entries: [Entry]
    /// Said in place of the rows when there are none.
    public let empty: String
    public var id: String { title }

    public init(title: String, length: Int? = nil, entries: [Entry], empty: String = "Nothing to clear") {
        self.title = title
        self.length = length ?? entries.count
        isWhole = length == nil
        self.empty = empty
        self.entries = Array(entries.prefix(self.length))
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
        /// A page to look at before deciding, offered beside the action.
        public let peek: Peek?
        /// The action is under way; the row shows that instead of offering it again.
        public let isBusy: Bool
        /// What it's made of. The row then opens a page with this list, to go through one by one.
        public let items: Ranking?

        public init(
            id: String, glyph: Glyph, title: String, detail: String? = nil, value: String, info: String? = nil,
            action: Action? = nil, peek: Peek? = nil, isBusy: Bool = false, items: Ranking? = nil
        ) {
            self.id = id
            self.glyph = glyph
            self.title = title
            self.detail = detail
            self.value = value
            self.info = info
            self.action = action
            self.peek = peek
            self.isBusy = isBusy
            self.items = items
        }
    }
}
