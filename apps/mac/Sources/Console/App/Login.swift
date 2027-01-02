import ConsoleKit
import ServiceManagement

/// Open Console at login, through the app's own login item. macOS may hold a new item until the user allows it.
@MainActor
final class Login {
    private let control = Switch(
        id: "login", permission: .backgroundActivity { SMAppService.mainApp.status == .enabled },
        turnOn: {
            let app = SMAppService.mainApp
            // Registering an item that still needs permission throws even though it worked, so the status decides.
            if app.status != .enabled, app.status != .requiresApproval {
                do { try app.register() } catch  where app.status != .requiresApproval { throw error } catch {}
            }
            if app.status == .requiresApproval { throw Switch.PermissionNeeded() }
        },
        turnOff: { try await SMAppService.mainApp.unregister() },
        abandon: { try await SMAppService.mainApp.unregister() },
        resume: { await Registration.follow(.mainApp, id: "login") },
        // Another process answers, so asking on the main thread would hold up the panel as it opens.
        read: { await Task.detached { SMAppService.mainApp.status == .enabled }.value })

    var card: Card {
        control.card(glyph: .icon(.rocket), title: "Open Console at login", detail: "Start with your Mac")
    }

    var notices: [Notice] { control.notices }
    func refresh() async { await control.refresh() }
}
