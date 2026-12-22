import ConsoleKit

extension Stim: Utility {
    public var name: String { "Power" }
    public var icon: Icon { .batteryFull }

    public var cards: [Card] {
        [
            card(
                .zap, title: "Stim", detail: "Display stays awake", mode: .stim,
                elsewhere: displayElsewhere.map { "On by \($0.name)" }),
            card(
                .lightning, title: "Stim+", detail: "Awake with lid closed", mode: .plus,
                elsewhere: sleepDisabledElsewhere ? "On by another app" : nil),
        ]
    }

    public var status: Status? {
        switch mode {
        case .off: nil
        case .stim: Status(icon: .zap, label: "Stim is on")
        case .plus: Status(icon: .lightning, label: "Stim+ is on", tone: .strong)
        }
    }

    /// Right-click a card to keep the Mac awake for a set time.
    private static let durations: [(String, Duration)] = [
        ("For 30 minutes", .seconds(30 * 60)), ("For 1 hour", .seconds(60 * 60)),
        ("For 2 hours", .seconds(2 * 60 * 60)), ("For 4 hours", .seconds(4 * 60 * 60)),
    ]

    private func options(_ mode: Mode) -> [Action] {
        var options = Self.durations.map { title, duration in
            Action(title) { [self] in Task { await select(mode, for: duration) } }
        }
        if endsAt != nil { options.append(Action("Until turned off") { [self] in keepOn() }) }
        return options
    }

    public var notices: [Notice] {
        var notices: [Notice] = []
        if access.isWaiting {
            notices.append(access.notice(then: turnOnPlus))
        }
        if let holder = displayElsewhere, !holder.isCaffeinate {
            notices.append(Notice("\(holder.name) is keeping the display awake"))
        }
        if sleepDisabledElsewhere {
            notices.append(Notice("Another app keeps your Mac awake with the lid closed"))
        }
        if let error { notices.append(Notice(error)) }
        return notices
    }

    public func panelDidOpen() { watchElsewhere() }
    public func panelDidClose() { stopWatchingElsewhere() }

    /// Another app's display hold, shown on the Stim card only while Console's own session isn't running.
    private var displayElsewhere: Elsewhere.Holder? { mode == .off ? elsewhere.display : nil }
    /// Sleep turned off by someone else. Stim+ turns it off too, so its own session never counts.
    private var sleepDisabledElsewhere: Bool { mode != .plus && !restorationPending && elsewhere.sleepDisabled }

    /// A card shows on when Console runs it, or when another app already does the same thing (`elsewhere` names
    /// it). Turning that off stops `caffeinate`; any other app has to be stopped in that app, as the notice says.
    /// Stim+ is Stim and more, so Stim shows on with it. Switching Stim off ends both; switching Stim+ off keeps Stim.
    private func card(_ icon: Icon, title: String, detail: String, mode: Mode, elsewhere: String?) -> Card {
        let own = self.mode == mode || (mode == .stim && self.mode == .plus)
        let waiting = mode == .plus && access.isWaiting
        let until = endsAt.map { "Until \($0.formatted(date: .omitted, time: .shortened))" }
        var card = Card(
            icon: icon, title: title, detail: own ? (until ?? detail) : elsewhere ?? detail,
            isOn: own || waiting || elsewhere != nil, isBusy: busy
        ) { [self] in
            if waiting { return access.cancel() }
            if !own, elsewhere != nil {
                if mode == .stim, let holder = displayElsewhere { stopCaffeinate(holder) }
                return
            }
            // Stim+ off keeps Stim: the Mac sleeps with the lid closed again, but not while it's open.
            Task { await select(own ? (mode == .plus ? .stim : .off) : mode) }
        }
        card.options = options(mode)
        return card
    }
}
