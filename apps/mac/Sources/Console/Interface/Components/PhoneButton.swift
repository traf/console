import ConsoleKit
import SwiftUI

/// Shows the code that links a phone, beside the panel, and what it's for.
struct PhoneButton: View {
    /// Kept together at the end, so it breaks into two even lines.
    static let purpose = "Scan to control Stim from\u{a0}your\u{a0}phone"
    let phone: Phone
    @State private var hovering = false
    @Environment(\.page) private var page

    var body: some View {
        Button {
            phone.isShown ? phone.hideCode() : phone.showCode()
        } label: {
            Icon.qrCode.square(Theme.Size.codeMark)
                .foregroundStyle(hovering || phone.isShown ? .secondary : .tertiary)
                // Room around the icon to hit it by, without making the heading taller.
                .contentShape(Rectangle().inset(by: -Theme.Space.tight))
        }
        .buttonStyle(Press())
        .background(NativePopover(isShown: phone.isShown, close: phone.hideCode) { LinkCode(phone: phone) })
        .onHover { hovering = $0 }
        .animation(Theme.Motion.hover, value: hovering)
        .onChange(of: page?.isShowing) { phone.hideCode() }
        .onDisappear { phone.hideCode() }
    }
}
