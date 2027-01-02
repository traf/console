import Foundation

/// A code that works once, for a new phone or for one moving to its Home Screen.
struct Ticket {
    let code: Code
    let ends: ContinuousClock.Instant
    /// The phone it takes the place of.
    let replaces: UUID?

    var secret: Secret { code.secret }
    var isGood: Bool { ends > .now }
}

/// A conversation, by how far it has come.
struct Talk {
    enum Stage {
        /// Nothing heard yet.
        case silent
        /// It named a secret, but hasn't proven that it has it.
        case answered(Owner)
        /// It proved it had a ticket, and was given a secret of its own. Linked once it says that's saved.
        case linking(LinkedPhone, with: Secret)
        case linked(UUID)
    }
    enum Owner {
        case phone(UUID)
        case ticket(Secret)
    }

    var stage = Stage.silent
    var session: Session?
    var installs = false
    var installedAt: ContinuousClock.Instant?
    var state: Remote.State?
    /// Taps under way, by switch.
    var busy: Set<String> = []

    var isLinked: Bool { if case .linked = stage { true } else { false } }

    /// The linked phone it's with.
    var owner: UUID? {
        switch stage {
        case .linked(let id), .answered(.phone(let id)): id
        default: nil
        }
    }
}

/// Everything a phone can say.
struct Words: Decodable {
    var hello: String?
    var installs: Bool?
    var saved: Bool?
    var tap: Int?
    var turn: String?
    var on: Bool?

    /// Nothing when it asks for more than a phone may.
    var request: Remote.Request? {
        if let turn, let on { .init(title: turn, isOn: on) } else { nil }
    }
}
