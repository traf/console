/// Something the user can do from a row: a short verb and what it does, such as a notice's fix or quitting an app.
public struct Action {
    public let title: String
    /// Asked in the button's place first, for what can't be undone: it takes a second click.
    public let confirmation: String?
    public let perform: @MainActor () -> Void

    public init(_ title: String, confirmation: String? = nil, perform: @escaping @MainActor () -> Void) {
        self.title = title
        self.confirmation = confirmation
        self.perform = perform
    }
}
