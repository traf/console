import Foundation
import Security

@objc public protocol StimServiceProtocol {
    func leaseVersion(reply: @escaping @Sendable (Int) -> Void)
    func renew(reply: @escaping @Sendable (String?) -> Void)
    func setEnabled(_ enabled: Bool, reply: @escaping @Sendable (String?) -> Void)
}

public enum StimService {
    public static let leaseVersion = 1
    public static let leaseDuration: TimeInterval = 6
    public static let renewalInterval: TimeInterval = 2
    public static let applicationIdentifier = "systems.visual.console"
    public static let name = "systems.visual.console.stim"
    public static let helperIdentifier = "systems.visual.console.stim-helper"
    public static let plist = name + ".plist"

    /// Authenticate the peer against our own Apple-issued signing team, never a PID or pathname.
    public static func requirement(identifier: String) throws -> String {
        var code: SecCode?
        var info: CFDictionary?
        var staticCode: SecStaticCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
            SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode,
            SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info)
                == errSecSuccess,
            let values = info as? [String: Any],
            let team = values[kSecCodeInfoTeamIdentifier as String] as? String,
            !team.isEmpty, team.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) })
        else {
            throw NSError(
                domain: name, code: 1,
                userInfo: [
                    NSLocalizedDescriptionKey:
                        "Stim+ needs Console and its helper signed with the same Apple development team. This ad-hoc build supports regular Stim."
                ])
        }
        return "anchor apple generic and identifier \"\(identifier)\" and certificate leaf[subject.OU] = \"\(team)\""
    }
}
