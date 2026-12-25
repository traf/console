import Foundation
import Testing

@testable import Console

@MainActor
struct PeekTests {
    @Test(arguments: [
        ("http://localhost:3000/login", true), ("http://127.0.0.1:3000", true), ("http://[::1]:3000", true),
        ("http://localhost:4000", false), ("https://example.com", false), ("http://localhost.example.com:3000", false),
        ("file:///etc/hosts", false),
    ])
    func staysOnItsServer(address: String, isHome: Bool) {
        #expect(StaysHome(port: 3000).isHome(URL(string: address)) == isHome)
    }

    @Test(arguments: [
        ("https://example.com/embed", true), ("about:blank", true), ("file:///etc/hosts", false),
        ("x-apple.systempreferences:com.apple.preference.security", false), ("tel:123", false),
    ])
    func showsOnlyWebContentInside(address: String, isWeb: Bool) {
        #expect(StaysHome(port: 3000).isWeb(URL(string: address)) == isWeb)
    }
}
