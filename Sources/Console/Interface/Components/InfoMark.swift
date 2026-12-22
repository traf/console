import AppKit
import ConsoleKit
import SwiftUI

/// A small info icon that explains, on hover, what a title can't: a native popover, quicker and easier to read than
/// a tooltip. The first paragraph says what it is; the rest is quieter.
struct InfoMark: View {
    let text: String
    @State private var isShown = false
    @State private var hover: Task<Void, Never>?

    var body: some View {
        Icon.circleInfo.frame(width: Theme.Size.mark, height: Theme.Size.mark)
            .foregroundStyle(isShown ? .secondary : .tertiary)
            .padding(Theme.Space.tight)
            .contentShape(Rectangle())
            .background(InfoPopover(text: text, isShown: isShown))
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
            .accessibilityHidden(true)
    }
}

/// SwiftUI's own `popover` closes itself on any click and can take focus, which would close the panel. This one
/// only follows the pointer, and clicks and scrolls pass through it.
struct InfoPopover: NSViewRepresentable {
    let text: String
    let isShown: Bool

    func makeCoordinator() -> NSPopover {
        let popover = NSPopover()
        popover.behavior = .applicationDefined
        return popover
    }

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        let popover = context.coordinator
        guard isShown, view.window != nil else { return popover.close() }
        guard !popover.isShown else { return }
        let content = NSHostingController(rootView: InfoText(text: text))
        content.sizingOptions = .preferredContentSize
        popover.contentViewController = content
        popover.show(relativeTo: view.bounds, of: view, preferredEdge: .maxY)
        content.view.window?.ignoresMouseEvents = true
    }

    static func dismantleNSView(_ view: NSView, coordinator: NSPopover) { coordinator.close() }
}

private struct InfoText: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.compact) {
            ForEach(Array(text.components(separatedBy: "\n\n").enumerated()), id: \.offset) { index, paragraph in
                Text(paragraph).foregroundStyle(index == 0 ? .primary : .secondary)
            }
        }
        .font(Theme.Typeface.detail)
        // Rows hold their text to one line, which would carry over.
        .lineLimit(nil)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: Theme.Size.info, alignment: .leading)
        .padding(Theme.Space.inset)
    }
}
