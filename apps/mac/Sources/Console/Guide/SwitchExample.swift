import AppKit
import ConsoleKit
import SwiftUI

/// Console's row as it looks in System Settings, its switch turning on over and over: what to look for, and what
/// to do there. A picture, not a control.
struct SwitchExample: View {
    private static let name = "Console"
    @State private var isOn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Row(glyph: .app(NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)), title: Self.name) {
            Toggle("", isOn: .constant(isOn || reduceMotion)).miniSwitch()
        }
        // System Settings looks the same in every theme.
        .look(.glass)
        .glass(Theme.Palette.glassOn, in: Theme.Shape.inset)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: Theme.Motion.example)
                withAnimation(Theme.Motion.page) { isOn.toggle() }
            }
        }
    }
}
