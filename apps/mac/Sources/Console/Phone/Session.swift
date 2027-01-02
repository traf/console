import CryptoKit
import Foundation

/// One conversation with one phone, encrypted end to end. The relay between them only sees noise.
///
/// Both sides mix a secret they already share with a key pair made for this conversation alone (Noise's NNpsk0, with
/// P-256, HKDF-SHA256 and AES-256-GCM, which CryptoKit and every phone's browser have built in). So:
/// - without the secret, nobody can listen in, join, or pose as either side
/// - with a secret stolen later, earlier conversations stay unreadable
/// - a message that was changed, repeated, dropped or moved doesn't open, which ends the conversation
struct Session {
    struct Refused: Error {}

    static let version = "console link 1"
    /// The first byte of each message.
    private enum Kind { static let unknown: UInt8 = 0, hello: UInt8 = 1, answer: UInt8 = 2, sealed: UInt8 = 3 }
    /// Sent to a phone whose secret this Mac doesn't know, or no longer does.
    static let unknown = Data([Kind.unknown])
    private static let nameLength = 16
    private static let keyLength = 65

    /// To send back, so the phone can work out the same keys.
    let answer: Data
    private let incoming: SymmetricKey
    private let outgoing: SymmetricKey
    private var received: UInt64 = 0
    private var sent: UInt64 = 0

    /// Which secret a phone says it has. Only a message it seals proves that.
    static func name(in hello: Data) -> Data? {
        let hello = Data(hello)
        guard hello.count == 1 + nameLength + keyLength, hello[0] == Kind.hello else { return nil }
        return hello[1..<1 + nameLength]
    }

    /// `mine` is only given by tests.
    init(hello: Data, secret: Secret, mine: P256.KeyAgreement.PrivateKey = .init()) throws {
        let hello = Data(hello)
        guard Self.name(in: hello) == secret.name else { throw Refused() }
        let theirs = try P256.KeyAgreement.PublicKey(x963Representation: hello.suffix(Self.keyLength))
        let shared = try mine.sharedSecretFromKeyAgreement(with: theirs)
        let own = mine.publicKey.x963Representation
        answer = Data([Kind.answer]) + own
        let keys = shared.hkdfDerivedSymmetricKey(
            using: SHA256.self, salt: secret.sign(Data(Self.version.utf8) + hello + answer),
            sharedInfo: Data("\(Self.version) keys".utf8), outputByteCount: 64
        ).withUnsafeBytes { Data($0) }
        incoming = SymmetricKey(data: keys.prefix(32))
        outgoing = SymmetricKey(data: keys.suffix(32))
    }

    mutating func open(_ message: Data) throws -> Data {
        let message = Data(message)
        guard message.count > 1 + 16, message[0] == Kind.sealed else { throw Refused() }
        let box = try AES.GCM.SealedBox(combined: Self.nonce(received) + message.dropFirst())
        let text = try AES.GCM.open(box, using: incoming)
        received += 1
        return text
    }

    mutating func seal(_ text: Data) throws -> Data {
        let box = try AES.GCM.seal(text, using: outgoing, nonce: .init(data: Self.nonce(sent)))
        sent += 1
        return Data([Kind.sealed]) + box.ciphertext + box.tag
    }

    /// Counts up and is never sent, so each message only opens in its own place.
    private static func nonce(_ count: UInt64) -> Data {
        Data(count: 4) + withUnsafeBytes(of: count.bigEndian) { Data($0) }
    }
}
