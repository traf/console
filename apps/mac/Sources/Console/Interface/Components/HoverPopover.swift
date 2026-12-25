import SwiftUI

extension View {
    /// A native popover while the pointer rests here. Clicks and scrolls pass through it.
    func hoverPopover(isShown: Binding<Bool>, @ViewBuilder content: @escaping () -> some View) -> some View {
        modifier(HoverPopover(isShown: isShown, popover: content))
    }
}

private struct HoverPopover<Popover: View>: ViewModifier {
    @Binding var isShown: Bool
    let popover: () -> Popover
    @State private var hover: Task<Void, Never>?

    func body(content: Content) -> some View {
        content
            .padding(Theme.Space.tight)
            .contentShape(Rectangle())
            .background(NativePopover(isShown: isShown, content: popover))
            .onHover { inside in
                hover?.cancel()
                guard inside else { return isShown = false }
                hover = Task {
                    try? await Task.sleep(for: Theme.Motion.hoverIntent)
                    if !Task.isCancelled { isShown = true }
                }
            }
            .padding(-Theme.Space.tight)
            .onDisappear {
                hover?.cancel()
                isShown = false
            }
    }
}
