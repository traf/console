import Foundation
import StimSupport

/// Accepts only connections signed by Console's own team and gives each its own `Session`.
final class Listener: NSObject, NSXPCListenerDelegate {
    let power = PowerSession()
    let requirement: String
    init(requirement: String) { self.requirement = requirement }
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.setCodeSigningRequirement(requirement)
        let session = Session(power: power)
        connection.exportedInterface = NSXPCInterface(with: StimServiceProtocol.self)
        connection.exportedObject = session
        connection.invalidationHandler = { session.disconnect() }
        connection.interruptionHandler = { [weak connection] in
            session.disconnect(); connection?.invalidate()
        }
        session.watchProcess(connection.processIdentifier)
        connection.resume()
        return true
    }
}
