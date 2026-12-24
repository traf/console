import ConsoleKit
import SwiftUI

/// A row's action. When it can't be undone, its question takes the button's place first, and the second click does it.
struct AskingButton: View {
    let action: Action
    var isLarge = false
    @Binding var isAsking: Bool

    var body: some View {
        ActionButton(title: isAsking ? action.confirmation ?? action.title : action.title, isLarge: isLarge) {
            if action.confirmation != nil, !isAsking { return isAsking = true }
            isAsking = false
            action.perform()
        }
    }
}
