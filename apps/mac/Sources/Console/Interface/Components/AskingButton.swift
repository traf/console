import ConsoleKit
import SwiftUI

/// A row's action. One that can't be undone asks first, in its own place, and takes a second click.
struct AskingButton: View {
    let action: Action
    /// Right before it happens.
    var willPerform: () -> Void = {}
    @State private var isAsking = false

    var body: some View {
        ActionButton(title: isAsking ? action.confirmation ?? action.title : action.title) {
            if action.confirmation != nil, !isAsking { return isAsking = true }
            isAsking = false
            willPerform()
            action.perform()
        }
    }
}
