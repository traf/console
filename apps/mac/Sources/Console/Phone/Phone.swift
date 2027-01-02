import AppKit
import ConsoleKit
import Observation

/// Phone control: a phone that scanned the code on this Mac can switch Stim & Stim+ on and off, from anywhere.
///
/// The Mac and the phone each call a relay, which passes on what it can't read (`Session`). Nothing listens on this Mac,
/// and it only calls while there's a phone to hear from. What a phone may do is `Remote`, and nothing else.
@MainActor @Observable
final class Phone {
    /// Where the relay and the web app are. Never read from a setting: whoever could change it could hand the user's phone
    /// another page.
    static let home = URL(string: "https://console.visual.systems")!
    /// How long a code works. Each works once.
    private static let codeLife = Duration.seconds(5 * 60)
    /// A code for the Home Screen, which the phone gets again before it runs out.
    private static let installLife = Duration.seconds(10 * 60)
    private static let installAgain = Duration.seconds(8 * 60)
    /// Before it says there's no connection.
    private static let connectWithin = Duration.seconds(8)
    private static let helloWithin = Duration.seconds(15)
    /// At most this often, so a phone on a slow network isn't left behind.
    private static let atMostEvery = Duration.milliseconds(100)
    /// More than the relay lets in, so it can't fill this Mac's memory either.
    private static let mostTalks = 32

    typealias MakeLine = @MainActor (@escaping @MainActor (Relay.Event) -> Void) -> any PhoneLine

    private(set) var isConnected = false
    private(set) var phones: [LinkedPhone] = []
    /// Shown until it's used, runs out or is put away.
    private(set) var code: URL?
    /// The code is up, or what's wrong instead.
    private(set) var isShown = false
    private(set) var error: String?
    /// The linked phones that are looking now.
    private(set) var present: Set<UUID> = []

    @ObservationIgnored private let remote: Remote
    @ObservationIgnored private let vault: any Vault
    @ObservationIgnored private let server: URL
    /// Nothing until it's read, and for as long as that fails, so it's never replaced by an empty list.
    @ObservationIgnored private var links: Links?
    @ObservationIgnored private var tickets: [Ticket] = []
    @ObservationIgnored private var talks: [UInt32: Talk] = [:]
    @ObservationIgnored private var isCalling = false
    @ObservationIgnored private var isWatching = false
    @ObservationIgnored private var sending: Task<Void, Never>?
    @ObservationIgnored private var showing: Task<Void, Never>?
    @ObservationIgnored private lazy var relay = line { [weak self] in self?.hear($0) }
    @ObservationIgnored private let line: MakeLine

    init(
        remote: Remote, vault: any Vault = KeychainVault(), server: URL = Phone.home, line: MakeLine? = nil
    ) {
        self.remote = remote
        self.vault = vault
        self.server = server
        self.line = line ?? { Relay(server: server, heard: $0) }
        // The theme isn't observed like the rest of what phones see.
        for name in [UserDefaults.didChangeNotification, NSColor.systemColorsDidChangeNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.tellSoon() }
            }
        }
    }

    /// The section of the panel it controls.
    var section: String { remote.section }

    // MARK: Linking

    /// Listens for linked phones, if there are any. Called at launch.
    func resume() {
        read()
        call()
    }

    /// Reads who's linked, unless that's known.
    private func read() {
        guard links == nil else { return }
        do {
            let read = try vault.load() ?? Links()
            links = read
            phones = read.phones
        } catch {
            self.error = Problem.text(for: error, or: "Linked phones didn’t load. Try again")
        }
    }

    func showCode() {
        error = nil
        isShown = true
        read()
        guard links != nil else { return }
        code = nil
        drop { $0.replaces == nil }
        showing?.cancel()
        showing = Task { [weak self] in
            let new = try? await Code.make()
            guard !Task.isCancelled else { return }
            guard let new else {
                self?.error = "The code didn’t load. Try again"
                return
            }
            self?.show(new)
            try? await Task.sleep(for: Self.connectWithin)
            guard !Task.isCancelled else { return }
            if self?.isConnected == false { self?.error = Self.offline }
            try? await Task.sleep(for: Self.codeLife - Self.connectWithin)
            if !Task.isCancelled { self?.hideCode() }
        }
        call()
    }

    private static let offline = "No connection to your phone. Check your internet"

    private func show(_ new: Code) {
        add(Ticket(code: new, ends: .now + Self.codeLife, replaces: nil))
        code = address(new)
    }

    /// Put away, it's no good to whoever saw it.
    func hideCode() {
        guard isShown else { return }
        isShown = false
        showing?.cancel()
        code = nil
        drop { $0.replaces == nil }
        call()
    }

    /// It can't come back without a new code, and is cut off now.
    func unlink(_ id: UUID) {
        guard var links else { return }
        links.phones.removeAll { $0.id == id }
        drop { $0.replaces == id }
        // The last one knew where to find this Mac.
        if links.phones.isEmpty { links.room = Room() }
        guard save(links) else { return }
        for (number, talk) in talks where talk.owner == id { hangUp(number) }
        if links.phones.isEmpty, isCalling {
            relay.stop()
            isCalling = false
            hangUp()
        }
        // The code that's up leads to the room it was made in.
        if links.phones.isEmpty, isShown { showCode() } else { call() }
    }

    /// The address holds everything after `#`, which browsers never send to a server.
    private func address(_ code: Code) -> URL? {
        var address = URLComponents(url: server, resolvingAgainstBaseURL: false)
        address?.path = "/"
        address?.fragment = code.text
        return address?.url
    }

    private func add(_ ticket: Ticket) {
        tickets.append(ticket)
        list(ticket)
    }

    private func drop(where isOver: (Ticket) -> Bool) {
        for ticket in tickets where isOver(ticket) { relay.list(ticket.code.name, for: 0) }
        tickets.removeAll(where: isOver)
    }

    private func list(_ ticket: Ticket) {
        let left = ContinuousClock.now.duration(to: ticket.ends).components.seconds
        relay.list(ticket.code.name, for: UInt32(max(left, 0)))
    }

    private func save(_ new: Links) -> Bool {
        do {
            try vault.save(new)
            links = new
            phones = new.phones
            error = nil
            return true
        } catch {
            self.error = Problem.text(for: error, or: "Linked phones didn’t save. Try again")
            return false
        }
    }

    // MARK: The line

    /// On the line only while there's someone who could call.
    private func call() {
        guard let links, !links.phones.isEmpty || isShown else {
            guard isCalling else { return }
            relay.stop()
            isCalling = false
            return hangUp()
        }
        guard !isCalling else { return relay.hurry() }
        isCalling = true
        relay.start(in: links.room)
    }

    private func hear(_ event: Relay.Event) {
        switch event {
        case .connected:
            isConnected = true
            if error == Self.offline { error = nil }
            // What was said while there was no line never got there.
            tickets.filter(\.isGood).forEach(list)
        case .disconnected: hangUp()
        case .opened(let number):
            guard talks.count < Self.mostTalks else { return relay.close(number) }
            talks[number] = Talk()
            Task { [weak self] in
                try? await Task.sleep(for: Self.helloWithin)
                guard let self, let talk = self.talks[number], !talk.isLinked else { return }
                self.hangUp(number)
            }
        case .closed(let number): forget(number)
        case .received(let number, let data):
            guard talks[number] != nil else { return }
            // Anything that isn't right ends it. The phone starts over.
            do { try hear(data, from: number) } catch { hangUp(number) }
        }
    }

    private func hangUp(_ number: UInt32) {
        relay.close(number)
        forget(number)
    }

    private func forget(_ number: UInt32) {
        talks[number] = nil
        update()
    }

    private func hangUp() {
        isConnected = false
        talks = [:]
        update()
    }

    private func hear(_ data: Data, from number: UInt32) throws {
        guard var talk = talks[number] else { return }
        if case .silent = talk.stage { return try greet(data, from: number) }
        guard let text = try talk.session?.open(data) else { throw Session.Refused() }
        talks[number]?.session = talk.session
        let words = try JSONDecoder().decode(Words.self, from: text)
        switch talk.stage {
        case .silent: throw Session.Refused()
        case .answered(let owner):
            guard let kind = words.hello else { throw Session.Refused() }
            talks[number]?.installs = words.installs == true
            try welcome(LinkedPhone.Kind(rawValue: kind) ?? .other, owner, number)
        case .linking(let phone, let secret):
            guard words.saved == true else { throw Session.Refused() }
            try link(phone, with: secret, number)
        case .linked: try answer(words, number)
        }
    }

    /// Works out the keys. Nothing is said yet: anyone could have sent this.
    private func greet(_ hello: Data, from number: UInt32) throws {
        guard let name = Session.name(in: hello) else { throw Session.Refused() }
        let owner: Talk.Owner, secret: Secret
        if let phone = phones.first(where: { $0.secret.name == name }) {
            (owner, secret) = (.phone(phone.id), phone.secret)
        } else if let ticket = tickets.first(where: { $0.isGood && $0.secret.name == name }) {
            (owner, secret) = (.ticket(ticket.secret), ticket.secret)
        } else {
            relay.send(Session.unknown, to: number)
            throw Session.Refused()
        }
        let session = try Session(hello: hello, secret: secret)
        talks[number]?.session = session
        talks[number]?.stage = .answered(owner)
        relay.send(session.answer, to: number)
    }

    /// It opened with a message only the secret's owner could have sealed.
    private func welcome(_ kind: LinkedPhone.Kind, _ owner: Talk.Owner, _ number: UInt32) throws {
        switch owner {
        case .phone(let id):
            guard phones.contains(where: { $0.id == id }) else { throw Session.Refused() }
            arrive(id, number)
        case .ticket(let secret):
            guard tickets.contains(where: { $0.isGood && $0.secret == secret }) else { throw Session.Refused() }
            let phone = LinkedPhone(id: UUID(), kind: kind, secret: Secret(), linked: .now)
            talks[number]?.stage = .linking(phone, with: secret)
            try say(["key": phone.secret.bytes.base64EncodedString()], to: number)
        }
    }

    /// The ticket is used up here and not before, so a phone that's cut off halfway can try again. Of two with the same
    /// one, only the first gets this far.
    private func link(_ phone: LinkedPhone, with secret: Secret, _ number: UInt32) throws {
        guard var links, let index = tickets.firstIndex(where: { $0.isGood && $0.secret == secret }) else {
            throw Session.Refused()
        }
        let old = tickets[index].replaces
        drop { $0.secret == secret }
        // It was unlinked while moving to the Home Screen.
        if let old, !links.phones.contains(where: { $0.id == old }) { throw Session.Refused() }
        links.phones.removeAll { $0.id == old }
        links.phones.append(phone)
        guard save(links) else {
            // Used up all the same.
            if old == nil { code = nil }
            throw Session.Refused()
        }
        drop { old != nil && $0.replaces == old }
        for (other, talk) in talks where other != number && old != nil && talk.owner == old { hangUp(other) }
        arrive(phone.id, number)
        if old == nil { hideCode() }
    }

    private func arrive(_ id: UUID, _ number: UInt32) {
        talks[number]?.stage = .linked(id)
        relay.know(number)
        update()
    }

    private func answer(_ words: Words, _ number: UInt32) throws {
        guard let request = words.request, let tap = words.tap else { throw Session.Refused() }
        // One at a time for each switch.
        guard talks[number]?.busy.insert(request.title).inserted == true else { return }
        Task { [weak self] in
            await self?.remote.perform(request)
            guard let self, self.talks[number]?.isLinked == true else { return }
            self.talks[number]?.busy.remove(request.title)
            // How it is now, then that it's done, so the phone never flips back and forth.
            self.tell(number)
            try? self.say(["done": tap], to: number)
        }
    }

    // MARK: Keeping phones up to date

    /// Follows who's here, and reads how things are as the first arrives.
    private func update() {
        present = Set(talks.values.compactMap { $0.isLinked ? $0.owner : nil })
        let isWatched = !present.isEmpty
        if isWatched != isWatching {
            isWatching = isWatched
            if isWatched {
                Task { await remote.refresh() }
            } else {
                sending?.cancel()
                sending = nil
            }
        }
        if isWatched { tellEveryone() }
    }

    private func tellSoon() {
        guard isWatching, sending == nil else { return }
        sending = Task { [weak self] in
            try? await Task.sleep(for: Self.atMostEvery)
            guard !Task.isCancelled else { return }
            self?.sending = nil
            self?.tellEveryone()
        }
    }

    private func tellEveryone() {
        // Whatever the panel would redraw for, phones hear about too.
        withObservationTracking {
            for number in talks.keys { tell(number) }
        } onChange: { [weak self] in
            Task { @MainActor in self?.tellSoon() }
        }
    }

    /// Only what has changed since it last heard.
    private func tell(_ number: UInt32) {
        guard let talk = talks[number], case .linked(let id) = talk.stage else { return }
        do {
            let state = remote.state
            if state != talk.state {
                talks[number]?.state = state
                try say(["state": state], to: number)
            }
            if talk.installs, talk.installedAt.map({ $0.duration(to: .now) > Self.installAgain }) ?? true {
                talks[number]?.installedAt = .now
                Task { [weak self] in
                    guard let code = await self?.installCode(for: id), self?.talks[number]?.owner == id else { return }
                    try? self?.say(["install": code.text], to: number)
                    // The next one, even if nothing else changes.
                    try? await Task.sleep(for: Self.installAgain)
                    self?.tell(number)
                }
            }
        } catch {
            hangUp(number)
        }
    }

    /// The one it had, while that still has a while to go: iPhones save the address and then connect again, and the app on
    /// the Home Screen comes with what was saved. An older one runs out by itself.
    private func installCode(for id: UUID) async -> Code? {
        drop { !$0.isGood }
        let enough = ContinuousClock.now + Self.installLife - Self.installAgain
        if let ticket = tickets.last(where: { $0.replaces == id && $0.ends > enough }) { return ticket.code }
        // It may have been unlinked meanwhile.
        guard let code = try? await Code.make(), phones.contains(where: { $0.id == id }) else { return nil }
        add(Ticket(code: code, ends: .now + Self.installLife, replaces: id))
        return code
    }

    private func say(_ words: some Encodable, to number: UInt32) throws {
        guard let sealed = try talks[number]?.session?.seal(JSONEncoder().encode(words)) else { return }
        relay.send(sealed, to: number)
    }
}
