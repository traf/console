import Foundation
import StimSupport

/// The privileged launch daemon behind Stim+. It only ever toggles `pmset disablesleep` for a leased session.
@main struct Helper {
    static func main() throws {
        guard geteuid() == 0 else { return }
        let delegate = try Listener(requirement: StimService.requirement(identifier: StimService.applicationIdentifier))
        let listener = NSXPCListener(machServiceName: StimService.name)
        listener.delegate = delegate
        listener.resume()
        signal(SIGTERM, SIG_IGN)
        let termination = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        termination.setEventHandler { delegate.power.shutdown { exit(0) } }
        termination.resume()
        // When Console is rebuilt or updated, its copy of this helper is replaced while this one keeps running. Restore
        // sleep and exit, so launchd starts the new copy and Console never talks to an outdated helper.
        let executable = open(Bundle.main.executablePath ?? CommandLine.arguments[0], O_EVTONLY)
        let replaced = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: executable, eventMask: [.write, .delete, .rename], queue: .main)
        replaced.setEventHandler {
            replaced.cancel()
            // Give the new copy time to finish being written and signed before launchd starts it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { delegate.power.shutdown { exit(0) } }
        }
        if executable >= 0 { replaced.resume() }
        withExtendedLifetime((listener, delegate, termination, replaced)) { RunLoop.current.run() }
    }
}
