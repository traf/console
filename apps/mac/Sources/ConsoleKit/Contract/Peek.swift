import Foundation

/// A page a row can show in a small window beside the panel, for a look before deciding. The utility says which page;
/// the app draws it.
public struct Peek {
    public let url: URL
    /// Opens it in the browser instead.
    public let open: Action
    /// It's still the same page there. Asked right before it's shown, since something else can have its port by now.
    public let isThere: @Sendable () -> Bool

    public init(url: URL, open: Action, isThere: @escaping @Sendable () -> Bool = { true }) {
        self.url = url
        self.open = open
        self.isThere = isThere
    }
}
