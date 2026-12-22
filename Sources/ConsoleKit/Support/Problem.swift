import Foundation

/// Something that went wrong, said the way a person would say it. Only these reach the panel: errors from macOS
/// read like "The operation couldn't be completed", so anything else shows the feature's own fallback instead.
public struct Problem: LocalizedError, Sendable {
    public let message: String
    public var errorDescription: String? { message }

    public init(_ message: String) { self.message = message }

    /// What to show for `error`: its own words if Console wrote them, otherwise `fallback`.
    public static func text(for error: any Error, or fallback: String) -> String {
        (error as? Problem)?.message ?? fallback
    }
}
