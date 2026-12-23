import Foundation
import ServiceManagement

/// Keeps something registered with macOS (a helper, a login item) pointing at this copy of Console. macOS records
/// where the app was when it registered, and moving it, by dragging it to Applications or updating it, leaves macOS
/// launching a copy that's gone.
@MainActor
public enum Registration {
    /// Registers `service` again when Console has moved or been updated since it was last registered here: macOS keeps
    /// the old launch settings until then. Registering keeps what the user already allowed.
    public static func follow(_ service: SMAppService, id: String) async {
        let key = "registration.\(id)"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        let here = "\(Bundle.main.bundlePath) \(build)"
        defer { UserDefaults.standard.set(here, forKey: key) }
        guard service.status == .enabled || service.status == .requiresApproval,
            UserDefaults.standard.string(forKey: key) != here
        else { return }
        await renew(service)
    }

    /// Registers it again now, such as when the helper running is from another version.
    public static func renew(_ service: SMAppService) async {
        try? await service.unregister()
        try? service.register()
    }
}
