import CommonCrypto
import CryptoKit
import Foundation

/// What a phone scans: 8 letters and numbers, and the secret they stand for. `unfold` in `session.js` is the phone's side.
///
/// Short enough to guess, so guessing is made slow: each try takes half a million rounds and a call to the relay, which
/// limits those, and the code is gone in minutes. The relay only hears its name, which takes as long to turn back.
struct Code: Sendable {
    static let length = 8
    /// None that look alike: no I, L, O or U.
    private static let letters = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
    private static let rounds: UInt32 = 500_000

    let text: String
    /// What the relay knows it by, to tell the phone which room this Mac is in.
    let name: Data
    let secret: Secret

    /// A new one. It takes a moment, so never on the main thread.
    @concurrent static func make() async throws -> Code {
        // 32 letters, so five bits of each random byte pick one evenly.
        try Code(String(Secret().bytes.prefix(length).map { letters[Int($0 & 31)] }))
    }

    init(_ text: String) throws {
        let salt = Array("console code 1".utf8)
        var bytes = Data(count: 64)
        let status = bytes.withUnsafeMutableBytes {
            CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2), text, text.utf8.count, salt, salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA512), Self.rounds,
                $0.bindMemory(to: UInt8.self).baseAddress, $0.count)
        }
        guard status == kCCSuccess, let secret = Secret(bytes.suffix(Secret.length)) else { throw Session.Refused() }
        (self.text, self.name, self.secret) = (text, Data(bytes.prefix(16)), secret)
    }
}
