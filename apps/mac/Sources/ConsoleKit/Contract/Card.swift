/// One switch in the panel: an icon, a name, what it does and whether it's on. Clicking the card toggles it.
public struct Card: Identifiable {
    public let glyph: Glyph
    public let title: String
    public let detail: String
    public let isOn: Bool
    /// Shows the switch as working and ignores clicks, while a change is still being confirmed.
    public let isBusy: Bool
    public let toggle: @MainActor () -> Void
    /// More ways to switch it on, offered when the card is right-clicked, such as for an hour.
    public var options: [Action] = []
    /// Turning it on closes the panel, for a change that can't be seen while the panel is open.
    public var closesPanel = false
    /// The other app that has it on, which only that app can turn off.
    public var holder: String?
    /// It opens something for a moment, so the card shows that instead of a switch.
    public var opens = false
    /// Live video it opens over the whole panel. It's then not a switch, but on while that's open.
    public var video: Video? { didSet { opens = video != nil } }
    public var id: String { title }

    public init(
        icon: Icon, title: String, detail: String, isOn: Bool, isBusy: Bool = false,
        toggle: @escaping @MainActor () -> Void
    ) {
        self.init(glyph: .icon(icon), title: title, detail: detail, isOn: isOn, isBusy: isBusy, toggle: toggle)
    }

    public init(
        glyph: Glyph, title: String, detail: String, isOn: Bool, isBusy: Bool = false,
        toggle: @escaping @MainActor () -> Void
    ) {
        self.glyph = glyph
        self.title = title
        self.detail = detail
        self.isOn = isOn
        self.isBusy = isBusy
        self.toggle = toggle
    }
}
