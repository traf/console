import ConsoleKit
import CryptoKit
import Foundation
import Testing

@testable import Console

/// Linking a phone and what it may do, with a made-up relay, keychain and room. Half of these are attacks.
@Suite(.serialized) @MainActor
final class PhoneTests {
    @Observable
    final class Lamp: Utility {
        let name = "Room", icon = Icon.zap
        var isOn = false
        var flips = 0
        var opened = 0
        var refreshes = 0
        var notices: [Notice] = []
        var cards: [Card] {
            var mirror = Card(icon: .zap, title: "Mirror", detail: "Look", isOn: false) { [self] in opened += 1 }
            mirror.opens = true
            let lamp = Card(icon: .zap, title: "Lamp", detail: "Light the room", isOn: isOn) { [self] in
                isOn.toggle()
                flips += 1
            }
            return [lamp, mirror]
        }
        func refresh() async { refreshes += 1 }
    }

    /// Two switches that take a moment, and share one busy state, as Stim & Stim+ do.
    @Observable
    final class Pair: Utility {
        let name = "Room", icon = Icon.zap
        var on: Set<String> = []
        var isBusy = false
        var overlaps = 0
        var cards: [Card] {
            ["Lamp", "Fan"].map { title in
                Card(icon: .zap, title: title, detail: "", isOn: on.contains(title), isBusy: isBusy) { [self] in
                    Task {
                        if isBusy { overlaps += 1 }
                        isBusy = true
                        try? await Task.sleep(for: .milliseconds(100))
                        on.formSymmetricDifference([title])
                        isBusy = false
                    }
                }
            }
        }
    }

    private final class Memory: Vault, @unchecked Sendable {
        var links: Links?
        var refuses = false
        func load() throws -> Links? { if refuses { throw Problem("Locked") } else { links } }
        func save(_ links: Links?) throws { if refuses { throw Problem("Locked") } else { self.links = links } }
    }

    private final class Wire: PhoneLine {
        var hear: @MainActor (Relay.Event) -> Void = { _ in }
        var room: Room?
        var sent: [UInt32: [Data]] = [:]
        var closed: Set<UInt32> = []
        /// Codes the relay would know, by name.
        var listed: [Data: UInt32] = [:]
        func start(in room: Room) { self.room = room }
        func stop() { room = nil }
        func send(_ data: Data, to phone: UInt32) { sent[phone, default: []].append(data) }
        func close(_ phone: UInt32) { closed.insert(phone) }
        /// Like the real one, whichever room had a code first keeps it.
        func list(_ code: Data, for seconds: UInt32) {
            guard let room, rooms[code, default: room.name] == room.name else { return }
            (listed[code], rooms[code]) = seconds == 0 ? (nil, nil) : (seconds, room.name)
        }
        func know(_ phone: UInt32) { known.insert(phone) }
        func hurry() { hurries += 1 }
        var rooms: [Data: Data] = [:]
        var known: Set<UInt32> = []
        var hurries = 0
    }

    /// The phone's side, as `session.js` has it.
    private final class Caller {
        let secret: Secret
        let pair = P256.KeyAgreement.PrivateKey()
        var out: SymmetricKey?, into: SymmetricKey?
        var sent: UInt64 = 0, received: UInt64 = 0
        var hello: Data { Data([1]) + secret.name + pair.publicKey.x963Representation }
        init(_ secret: Secret) { self.secret = secret }

        func meet(_ answer: Data) throws {
            let theirs = try P256.KeyAgreement.PublicKey(x963Representation: answer.dropFirst())
            let keys = try pair.sharedSecretFromKeyAgreement(with: theirs).hkdfDerivedSymmetricKey(
                using: SHA256.self, salt: secret.sign(Data("console link 1".utf8) + hello + answer),
                sharedInfo: Data("console link 1 keys".utf8), outputByteCount: 64
            ).withUnsafeBytes { Data($0) }
            (out, into) = (SymmetricKey(data: keys.prefix(32)), SymmetricKey(data: keys.suffix(32)))
        }
        func nonce(_ count: UInt64) throws -> AES.GCM.Nonce {
            try .init(data: Data(count: 4) + withUnsafeBytes(of: count.bigEndian) { Data($0) })
        }
        func seal(_ text: String) throws -> Data {
            defer { sent += 1 }
            let box = try AES.GCM.seal(Data(text.utf8), using: #require(out), nonce: nonce(sent))
            return Data([3]) + box.ciphertext + box.tag
        }
        func open(_ data: Data) throws -> [String: Any] {
            defer { received += 1 }
            let box = try AES.GCM.SealedBox(combined: Data(nonce(received)) + data.dropFirst())
            let text = try AES.GCM.open(box, using: #require(into))
            return try #require(JSONSerialization.jsonObject(with: text) as? [String: Any])
        }
    }

    private let lamp = Lamp(), vault = Memory(), wire = Wire()
    private lazy var phone = make()
    private var last: UInt32 = 0

    private func make() -> Phone {
        Phone(remote: Remote(stim: lamp), vault: vault) { [wire] in
            wire.hear = $0
            return wire
        }
    }

    // MARK: Helpers

    private func code() async throws -> Secret {
        phone.showCode()
        await settle { phone.code != nil }
        #expect(wire.room != nil)
        return try secret(in: #require(phone.code?.fragment))
    }

    private func secret(in text: String) throws -> Secret {
        #expect(text.count == Code.length)
        let code = try Code(text)
        #expect(wire.listed[code.name] != nil)
        return code.secret
    }

    /// The code for the Home Screen, which comes a moment later.
    private func install(_ caller: Caller, _ number: UInt32) async throws -> String {
        var install: String?
        for _ in 0..<200 where install == nil {
            try await Task.sleep(for: .milliseconds(10))
            install = try heard(caller, number)["install"] as? String
        }
        return try #require(install)
    }

    /// Everything the Mac has said to it since the last time.
    private func heard(_ caller: Caller, _ number: UInt32) throws -> [String: Any] {
        defer { wire.sent[number] = [] }
        return try (wire.sent[number] ?? []).reduce(into: [:]) { all, data in
            all.merge(try caller.open(data)) { $1 }
        }
    }

    private func dial(_ secret: Secret) throws -> (Caller, UInt32) {
        last += 1
        let caller = Caller(secret)
        wire.hear(.opened(last))
        wire.hear(.received(last, caller.hello))
        let answer = try #require(wire.sent[last]?.first)
        wire.sent[last] = []
        if answer.count > 1 { try caller.meet(answer) }
        return (caller, last)
    }

    private func say(_ text: String, _ caller: Caller, _ number: UInt32) throws {
        wire.hear(.received(number, try caller.seal(text)))
    }

    /// Links a new phone with a code, and hangs on.
    private func link(_ code: Secret, installs: Bool = false) throws -> (Secret, Caller, UInt32) {
        let (caller, number) = try dial(code)
        try say(#"{"hello":"iPhone","installs":\#(installs)}"#, caller, number)
        let key = try #require(heard(caller, number)["key"] as? String)
        #expect(!wire.closed.contains(number))
        try say(#"{"saved":true}"#, caller, number)
        return (try #require(Secret(Data(base64Encoded: key)!)), caller, number)
    }

    private func settle(_ isDone: () -> Bool) async {
        for _ in 0..<200 where !isDone() { try? await Task.sleep(for: .milliseconds(10)) }
    }

    // MARK: Linking

    @Test func matchesThePhoneToTheByte() throws {
        struct Vectors: Decodable {
            struct Key: Decodable { let d: String }
            struct Message: Decodable { let text: String, sealed: String }
            struct Short: Decodable { let text: String, name: String, secret: String }
            let code: Short, secret: String, mac: Key, hello: String, answer: String
            let toMac: [Message], toPhone: [Message]
        }
        func bytes(_ hex: String) -> Data {
            Data(stride(from: 0, to: hex.count, by: 2).map { UInt8(hex.dropFirst($0).prefix(2), radix: 16)! })
        }
        let file = URL(filePath: #filePath).appending(path: "../../../phone/test/vectors.json").standardized
        let vectors = try JSONDecoder().decode(Vectors.self, from: Data(contentsOf: file))
        let code = try Code(vectors.code.text)
        #expect(code.name == bytes(vectors.code.name) && code.secret.bytes == bytes(vectors.code.secret))
        var d = vectors.mac.d.replacing("-", with: "+").replacing("_", with: "/")
        while d.count % 4 != 0 { d += "=" }
        var session = try Session(
            hello: bytes(vectors.hello), secret: #require(Secret(bytes(vectors.secret))),
            mine: .init(rawRepresentation: #require(Data(base64Encoded: d))))
        #expect(session.answer == bytes(vectors.answer))
        for each in vectors.toMac { #expect(try session.open(bytes(each.sealed)) == Data(each.text.utf8)) }
        for each in vectors.toPhone { #expect(try session.seal(Data(each.text.utf8)) == bytes(each.sealed)) }
    }

    @Test func aScannedCodeLinksAPhoneThatCanComeBack() async throws {
        phone.resume()
        #expect(wire.room == nil)
        let (secret, caller, number) = try await link(code())
        #expect(vault.links?.phones.map(\.secret) == [secret])
        #expect(phone.code == nil)
        #expect(phone.present.count == 1)
        #expect(try heard(caller, number)["state"] != nil)
        wire.hear(.closed(number))
        #expect(phone.present.isEmpty)

        phone = make()
        phone.resume()
        let (again, next) = try dial(secret)
        try say(#"{"hello":"iPhone"}"#, again, next)
        #expect(Set(try heard(again, next).keys) == ["state"])
    }

    @Test func aCodeWorksOnceAndOnlyWhileItsUp() async throws {
        phone.resume()
        let used = try await code()
        _ = try link(used)
        #expect(try dial(used).0.out == nil)
        let put = try await code()
        phone.hideCode()
        #expect(try dial(put).0.out == nil)
        let replaced = try await code()
        _ = try await code()
        #expect(try dial(replaced).0.out == nil)
        #expect(phone.phones.count == 1)
    }

    @Test func aCodeIsListedOnlyWhileItWorks() async throws {
        phone.resume()
        let code = try await code()
        #expect(wire.listed.count == 1)
        // The line came up after the code did, or dropped.
        wire.listed = [:]
        wire.hear(.disconnected)
        wire.hear(.connected)
        #expect(wire.listed.count == 1)
        _ = try link(code)
        #expect(wire.listed.isEmpty)
        _ = try await self.code()
        phone.hideCode()
        #expect(wire.listed.isEmpty)
        // Put away before it was ready.
        phone.showCode()
        phone.hideCode()
        try await Task.sleep(for: .milliseconds(500))
        #expect(wire.listed.isEmpty && phone.code == nil)
    }

    @Test func unlinkingTheLastPhoneShowsACodeThatLeadsToTheNewRoom() async throws {
        phone.resume()
        _ = try await link(code())
        let old = try await code()
        phone.unlink(phone.phones[0].id)
        await settle { phone.code != nil }
        let new = try #require(phone.code?.fragment)
        #expect(try wire.rooms[Code(new).name] == wire.room?.name)
        #expect(try dial(old).0.out == nil)
        _ = try link(secret(in: new))
        #expect(phone.phones.count == 1)
    }

    @Test func onlyALinkedPhoneIsKnownToTheRelay() async throws {
        phone.resume()
        let code = try await code()
        _ = try dial(code)
        #expect(wire.known.isEmpty)
        let (_, _, number) = try link(code)
        #expect(wire.known == [number])
        let hurries = wire.hurries
        phone.showCode()
        #expect(wire.hurries > hurries)
    }

    @Test func codesAreNeverTheSame() async throws {
        let codes = [try await Code.make(), try await Code.make(), try await Code.make()]
        #expect(Set(codes.map(\.text)).count == 3 && Set(codes.map(\.name)).count == 3)
        #expect(codes.allSatisfy { $0.text.wholeMatch(of: /[0-9A-HJKMNP-TV-Z]{8}/) != nil })
    }

    @Test func aCrowdIsTurnedAway() async throws {
        phone.resume()
        _ = try await code()
        for number in 1...40 { wire.hear(.opened(UInt32(number))) }
        #expect(wire.closed == Set(33...40))
    }

    @Test func twoPhonesCantShareACode() async throws {
        phone.resume()
        let code = try await code()
        let (first, one) = try dial(code), (second, two) = try dial(code)
        try say(#"{"hello":"iPhone"}"#, first, one)
        try say(#"{"hello":"iPhone"}"#, second, two)
        try say(#"{"saved":true}"#, first, one)
        try say(#"{"saved":true}"#, second, two)
        #expect(wire.closed == [two])
        #expect(phone.phones.count == 1)
    }

    @Test func aPhoneCutOffHalfwayCanTryAgain() async throws {
        phone.resume()
        let code = try await code()
        let (caller, number) = try dial(code)
        try say(#"{"hello":"iPhone"}"#, caller, number)
        wire.hear(.closed(number))
        #expect(phone.phones.isEmpty)
        _ = try link(code)
        #expect(phone.phones.count == 1)
    }

    @Test func seeingACodesNameIsntEnough() async throws {
        phone.resume()
        // What the relay sees of a real phone, said again with a key pair of its own.
        let real = Caller(try await code()), thief = Caller(Secret())
        wire.hear(.opened(1))
        wire.hear(.received(1, Data([1]) + real.secret.name + thief.pair.publicKey.x963Representation))
        try thief.meet(#require(wire.sent[1]?.first))
        wire.sent[1] = []
        try say(#"{"hello":"iPhone"}"#, thief, 1)
        #expect(wire.closed == [1] && wire.sent[1] == [])
        #expect(phone.phones.isEmpty && phone.code != nil)
    }

    @Test func movingToTheHomeScreenReplacesTheLinkOnce() async throws {
        phone.resume()
        let (old, safari, one) = try await link(code(), installs: true)
        let moved = try await secret(in: install(safari, one))
        let (new, _, _) = try link(moved)
        #expect(vault.links?.phones.map(\.secret) == [new])
        #expect(wire.closed.contains(one))
        #expect(try dial(old).0.out == nil)
        #expect(try dial(moved).0.out == nil)
    }

    @Test func theHomeScreensCodeOutlivesTheConnection() async throws {
        phone.resume()
        let (key, safari, one) = try await link(code(), installs: true)
        let first = try await install(safari, one)
        wire.hear(.closed(one))
        let (again, two) = try dial(key)
        try say(#"{"hello":"iPhone","installs":true}"#, again, two)
        #expect(try await install(again, two) == first)
        _ = try link(secret(in: first))
        #expect(phone.phones.count == 1)
    }

    @Test func unlinkingCutsItOffAndForgetsIt() async throws {
        phone.resume()
        let (secret, _, number) = try await link(code(), installs: true)
        let room = wire.room
        phone.unlink(phone.phones[0].id)
        #expect(wire.closed.contains(number))
        #expect(wire.room == nil && vault.links?.phones == [])
        _ = try await code()
        #expect(wire.room != room)
        #expect(try dial(secret).0.out == nil)
    }

    @Test func aLockedKeychainLinksNobodyAndLosesNothing() async throws {
        phone.resume()
        let (kept, _, _) = try await link(code())
        let (caller, number) = try await dial(code())
        try say(#"{"hello":"iPad"}"#, caller, number)
        vault.refuses = true
        try say(#"{"saved":true}"#, caller, number)
        #expect(phone.phones.count == 1 && phone.error != nil && phone.code == nil)
        #expect(vault.links?.phones.map(\.secret) == [kept])
        phone = make()
        phone.showCode()
        #expect(phone.code == nil && phone.error != nil)
    }

    // MARK: Doing

    @Test func turnsASwitchToWhatWasAskedNotTheOtherWay() async throws {
        phone.resume()
        let (_, caller, number) = try await link(code())
        _ = try heard(caller, number)
        for tap in 1...2 {
            try say(#"{"turn":"Lamp","on":true,"tap":\#(tap)}"#, caller, number)
            try await Task.sleep(for: .milliseconds(200))
            #expect(try heard(caller, number)["done"] as? Int == tap)
        }
        #expect(lamp.isOn && lamp.flips == 1)
    }

    @Test func aPhoneFollowsTheTheme() async throws {
        defer { UserDefaults.standard.removeObject(forKey: Look.key) }
        phone.resume()
        let (_, caller, number) = try await link(code())
        func look(_ heard: [String: Any]) -> String? {
            ((heard["state"] as? [String: Any])?["style"] as? [String: Any])?["look"] as? String
        }
        #expect(look(try heard(caller, number)) == "glass")
        UserDefaults.standard.set("dot", forKey: Look.key)
        await settle { wire.sent[number]?.isEmpty == false }
        #expect(look(try heard(caller, number)) == "dot")
        #expect(ToggleColor.green.hex(in: .aqua).wholeMatch(of: /#[0-9a-f]{6}/) != nil)
    }

    @Test func quickTapsTakeTurns() async {
        let pair = Pair()
        let remote = Remote(stim: pair)
        let taps = [("Lamp", true), ("Fan", true), ("Lamp", false), ("Fan", false), ("Lamp", true)].map { title, isOn in
            Task { await remote.perform(.init(title: title, isOn: isOn)) }
        }
        for tap in taps { await tap.value }
        #expect(pair.overlaps == 0)
        #expect(pair.on == ["Lamp"])
    }

    @Test func cantReachWhatIsntASwitch() async throws {
        phone.resume()
        let (_, caller, number) = try await link(code())
        let state = try #require(heard(caller, number)["state"] as? [String: Any])
        let text = String(decoding: try JSONSerialization.data(withJSONObject: state), as: UTF8.self)
        #expect(text.contains("Lamp") && !text.contains("Mirror") && !text.contains("Phone control"))
        for (tap, title) in ["Mirror", "Phone control", "Update automatically"].enumerated() {
            try say(#"{"turn":"\#(title)","on":true,"tap":\#(tap)}"#, caller, number)
        }
        try await Task.sleep(for: .milliseconds(200))
        #expect(lamp.opened == 0 && lamp.flips == 0)
    }

    @Test(arguments: [
        #"{"quit":"Finder"}"#, "{}", "nonsense", #"{"turn":"Lamp"}"#, #"{"pick":"Theme","to":"mono","tap":1}"#,
        #"{"hello":"iPhone"}"#,
    ])
    func anythingElseEndsTheConversation(text: String) async throws {
        phone.resume()
        let (_, caller, number) = try await link(code())
        try say(text, caller, number)
        #expect(wire.closed == [number])
    }

    @Test func aRepeatedOrChangedMessageEndsTheConversation() async throws {
        phone.resume()
        for change in 0..<2 {
            let (_, caller, number) = try await link(code())
            var message = try caller.seal(#"{"turn":"Fan","on":true,"tap":1}"#)
            if change == 1 { message[message.count - 1] ^= 1 } else { wire.hear(.received(number, message)) }
            #expect(!wire.closed.contains(number))
            wire.hear(.received(number, message))
            #expect(wire.closed.contains(number))
        }
    }

    @Test func noiseIsRefused() async throws {
        phone.resume()
        _ = try await code()
        for noise in [Data(), Data([1]), Data(count: 82), Data([1]) + Data(count: 81), Data(repeating: 3, count: 4096)]
        {
            last += 1
            wire.hear(.opened(last))
            wire.hear(.received(last, noise))
            #expect(wire.closed.contains(last))
        }
    }
}
