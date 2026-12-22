import Testing

@testable import Activity

/// Quitting a part of macOS does nothing useful at best and logs the user out at worst.
struct QuitTests {
    @Test(arguments: [
        "/System/Library/CoreServices/NotificationCenter.app", "/System/Library/CoreServices/loginwindow.app",
        "/System/Library/CoreServices/Finder.app", "/System/Library/CoreServices/Dock.app",
        "/System/Volumes/Preboot/Cryptexes/App/System/Library/CoreServices/PasswordManagerBrowserExtensionHelper.app",
    ])
    func leavesMacOSAlone(path: String) {
        #expect(Quit.isPartOfMacOS(path, inDock: [path]))
    }

    @Test(arguments: [
        "/System/Applications/Mail.app", "/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app",
        "/Applications/Dia.app", "/Users/me/Applications/Tool.app", AppMemory.simulators,
    ])
    func offersAppsTheUserOpens(path: String) {
        #expect(!Quit.isPartOfMacOS(path, inDock: [path]))
    }

    @Test func backgroundAppleAppsArePartOfMacOS() {
        #expect(Quit.isPartOfMacOS("/System/Applications/Siri AI.app", inDock: []))
    }
}
