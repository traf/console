import Foundation
import Security
import ServiceManagement

/// Keeps something registered with macOS (a helper, a login item) pointing at this copy of Console. macOS records
/// where the app was when it registered, and moving it, by dragging it to Applications or updating it, leaves macOS
/// launching a copy that's gone. It also records who signed it, and won't launch a copy signed by anyone else.
@MainActor
public enum Registration {
    /// One at a time. While the login item is off to be registered again, macOS refuses to start the helper.
    private static var last: Task<Void, Never>?

    /// Registers `service` again when Console has moved or been updated since it was last registered here: macOS keeps
    /// the old launch settings until then. Registering keeps what the user already allowed.
    public static func follow(_ service: SMAppService, id: String) async {
        await next { await check(service, id: id) }
    }

    private static func check(_ service: SMAppService, id: String) async {
        let key = "registration.\(id)"
        let here = "\(Bundle.main.bundlePath) \(signature)"
        defer { UserDefaults.standard.set(here, forKey: key) }
        guard service.status == .enabled || service.status == .requiresApproval,
            UserDefaults.standard.string(forKey: key) != here
        else { return }
        await register(service)
    }

    /// This exact build's. A version number stays the same when it's built again.
    private static var signature: String {
        var code: SecCode?
        var file: SecStaticCode?
        var info: CFDictionary?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
            SecCodeCopyStaticCode(code, [], &file) == errSecSuccess, let file,
            SecCodeCopySigningInformation(file, [], &info) == errSecSuccess,
            let hash = (info as? [CFString: Any])?[kSecCodeInfoUnique] as? Data
        else { return Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "" }
        return hash.map { String(format: "%02x", $0) }.joined()
    }

    /// Registers it again now, such as when the helper running is from another version.
    public static func renew(_ service: SMAppService) async {
        await next { await register(service) }
    }

    /// macOS can take a moment to accept what it has just let go of.
    private static func register(_ service: SMAppService) async {
        try? await service.unregister()
        for _ in 0..<10 {
            try? service.register()
            if service.status == .enabled || service.status == .requiresApproval { return }
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    private static func next(_ work: @escaping @MainActor () async -> Void) async {
        let task = Task { [last] in
            await last?.value
            await work()
        }
        last = task
        await task.value
    }
}
