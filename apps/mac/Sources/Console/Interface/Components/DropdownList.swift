import ConsoleKit
import SwiftUI

/// An open dropdown's choices, with a check on the picked one. The pointer and the arrow keys move the same highlight.
struct DropdownList: View {
    struct Choice {
        let name: String
        let mark: AnyView
    }

    let choices: [Choice]
    let picked: Int
    let pick: (Int) -> Void
    let close: () -> Void
    @State private var highlighted: Int?
    @Environment(\.look) private var look
    @FocusState private var isFocused: Bool

    var height: CGFloat { CGFloat(choices.count) * Theme.Size.control + 2 * Theme.Space.tight }

    var body: some View {
        VStack(spacing: 0) { ForEach(choices.indices, id: \.self) { option($0) } }
            .padding(Theme.Space.tight)
            .frame(width: Theme.Size.dropdown)
            .glass(Theme.Palette.glassRaised, in: look.card)
            .focusable()
            .focusEffectDisabled()
            .focused($isFocused)
            .onAppear { isFocused = true }
            .onKeyPress(.upArrow) { move(by: -1) }
            .onKeyPress(.downArrow) { move(by: 1) }
            .onKeyPress(keys: [.return, .space]) { _ in choose(highlighted ?? picked) }
            .onKeyPress(.escape) {
                close()
                return .handled
            }
    }

    private func option(_ index: Int) -> some View {
        let isHighlighted = index == highlighted
        return Button {
            _ = choose(index)
        } label: {
            HStack(spacing: Theme.Space.compact) {
                choices[index].mark
                Text(choices[index].name).font(Theme.Typeface.detail)
                Spacer(minLength: 0)
                if index == picked { Icon.checkmark.square(Theme.Size.mark) }
            }
            .foregroundStyle(isHighlighted || index == picked ? .primary : .secondary)
            .padding(.horizontal, Theme.Space.compact)
            .frame(height: Theme.Size.control)
            .background(isHighlighted ? Theme.Palette.mark : .clear, in: look.nested)
            .contentShape(Rectangle())
        }
        .buttonStyle(Press())
        .onHover { inside in
            if inside { highlighted = index } else if highlighted == index { highlighted = nil }
        }
    }

    private func move(by step: Int) -> KeyPress.Result {
        highlighted = min(max((highlighted ?? picked) + step, 0), choices.count - 1)
        return .handled
    }

    private func choose(_ index: Int) -> KeyPress.Result {
        pick(index)
        close()
        return .handled
    }
}
