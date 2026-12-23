import AppKit
import SwiftUI

/// Sets a keyboard shortcut: click it, then type the new one. Escape keeps the old one and Delete turns it off, as in
/// System Settings.
struct ShortcutRow: View {
    let title: String
    let hotkey: Hotkey
    @State private var isRecording = false
    @State private var monitor: Any?
    @Environment(\.isPageShowing) private var isPageShowing

    private var keys: String { isRecording ? "Type shortcut" : hotkey.keys?.symbols ?? "None" }

    var body: some View {
        RowButton(title: title) {
            isRecording.toggle()
        } control: { _ in
            Shortcut(keys, isField: true)
        }
        .onChange(of: isRecording) { isRecording ? listen() : stop() }
        .onChange(of: isPageShowing) { isRecording = false }
        .onDisappear {
            isRecording = false
            stop()
        }
        .accessibilityHint("Changes the shortcut. Delete turns it off")
    }

    private func listen() {
        hotkey.isPaused = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseUp]) { event in
            guard event.type == .keyDown else {
                // A click anywhere stops it, once it has landed: one on this row does too, and mustn't start it again.
                Task { isRecording = false }
                return event
            }
            type(Keys(code: event.keyCode, modifiers: event.modifierFlags))
            return nil
        }
    }

    private func type(_ keys: Keys) {
        switch (keys.code, keys.modifiers) {
        case (53, []): break
        case (51, []): hotkey.keys = nil
        default:
            guard keys.isFree else { return NSSound.beep() }
            hotkey.keys = keys
        }
        isRecording = false
    }

    private func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        hotkey.isPaused = false
    }
}
