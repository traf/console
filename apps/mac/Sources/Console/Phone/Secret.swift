import CryptoKit
import Foundation
import Security

/// 32 random bytes that a phone and this Mac both know, and nobody else. A code stands for one that works once; a
/// linked phone holds one of its own.
struct Secret: Codable, Hashable, Sendable {
    static let length = 32
    let bytes: Data

    /// Straight from macOS's own source of randomness.
    init() { bytes = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) } }

    init?(_ bytes: Data) {
        guard bytes.count == Self.length else { return nil }
        self.bytes = Data(bytes)
    }

    func sign(_ data: Data) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: data, using: SymmetricKey(data: bytes)))
    }

    /// What a phone calls it when it says hello. Tells nothing about the secret itself.
    var name: Data { sign(Data("\(Session.version) name".utf8)).prefix(16) }
}

/// The room on the relay where phones find this Mac. Its name comes from a secret only this Mac has, so nobody else can
/// take its place there, not even a linked phone.
struct Room: Codable, Equatable, Sendable {
    let secret: Secret

    init() { secret = Secret() }

    var name: Data { Data(SHA256.hash(data: secret.bytes).prefix(16)) }
}

extension Data {
    var hex: String { map { String(format: "%02x", $0) }.joined() }
}
