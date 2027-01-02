import ConsoleKit
import Foundation
import Security

/// What this Mac remembers about its phones.
struct Links: Codable, Equatable, Sendable {
    /// Which one it is. Moving to a new Mac copies the keychain, and two can't share a room.
    var mac: UUID?
    var room = Room()
    var phones: [LinkedPhone] = []
}

struct LinkedPhone: Codable, Identifiable, Equatable, Sendable {
    /// Only what Console has a word for, so a phone can't put text of its own on the panel.
    enum Kind: String, Codable, Sendable {
        case iPhone, iPad, android = "Android", other = "Browser"
    }

    let id: UUID
    let kind: Kind
    let secret: Secret
    let linked: Date
}

/// Where they're kept.
protocol Vault: Sendable {
    func load() throws -> Links?
    /// Nothing deletes them.
    func save(_ links: Links?) throws
}

/// The user's login keychain: encrypted by macOS, only for Console, and never synced to another device.
struct KeychainVault: Vault {
    private static var item: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword, kSecAttrService: "systems.visual.console.phone",
            kSecAttrAccount: "links",
        ]
    }

    func load() throws -> Links? {
        var found: CFTypeRef?
        let status = SecItemCopyMatching(
            Self.item.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 } as CFDictionary, &found)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = found as? Data else { throw Self.problem("read", status) }
        // Damaged, it lets nobody in, so starting over loses nothing.
        let links = try? JSONDecoder().decode(Links.self, from: data)
        return links?.mac == nil || links?.mac == Self.mac ? links : nil
    }

    func save(_ links: Links?) throws {
        guard var links else {
            let status = SecItemDelete(Self.item as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw Self.problem("cleared", status) }
            return
        }
        links.mac = Self.mac
        let data = try JSONEncoder().encode(links)
        var status = SecItemUpdate(Self.item as CFDictionary, [kSecValueData: data] as CFDictionary)
        if status == errSecItemNotFound {
            let new: [CFString: Any] = [
                kSecValueData: data, kSecAttrLabel: "Console linked phones", kSecAttrSynchronizable: false,
            ]
            status = SecItemAdd(Self.item.merging(new) { $1 } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw Self.problem("saved", status) }
    }

    private static let mac: UUID? = {
        var id = UUID().uuid
        var wait = timespec(tv_sec: 1, tv_nsec: 0)
        return withUnsafeMutableBytes(of: &id) { gethostuuid($0.bindMemory(to: UInt8.self).baseAddress!, &wait) } == 0
            ? UUID(uuid: id) : nil
    }()

    private static func problem(_ what: String, _ status: OSStatus) -> Problem {
        Log.phone.error("Linked phones couldn't be \(what): \(status)")
        return Problem("Keychain didn’t open. Unlock it and try again")
    }
}
