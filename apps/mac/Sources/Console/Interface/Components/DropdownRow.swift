import ConsoleKit
import SwiftUI

/// What a `DropdownRow` picks from: an enum of a few choices, saved by its raw value.
protocol DropdownChoice: Hashable, CaseIterable {
    var name: String { get }
}

extension DropdownChoice where Self: RawRepresentable, RawValue == String {
    var name: String { rawValue.capitalized }
}

/// A row that picks one of a few choices, and shows the one picked. Clicking it opens them over the page, which needs
/// `dropdowns()`. Every dropdown in Console is one.
struct DropdownRow<Choice: DropdownChoice, Mark: View>: View {
    let title: String
    @Binding var choice: Choice
    /// What stands for a choice in the list, beside its name.
    @ViewBuilder let mark: (Choice) -> Mark
    @State private var isOpen = false
    @Environment(\.isPageShowing) private var isPageShowing

    private var choices: [Choice] { Array(Choice.allCases) }

    var body: some View {
        RowButton(title: title) {
            isOpen.toggle()
        } control: { hovering in
            HStack(spacing: Theme.Space.tight) {
                Text(choice.name).font(Theme.Typeface.detail).textTransition(choice.name)
                Icon.chevronGrabber.square(Theme.Size.mark)
            }
            .foregroundStyle(hovering || isOpen ? .primary : .secondary)
        }
        .dropdown(isOpen ? list : nil)
        .onChange(of: isPageShowing) { isOpen = false }
        .onDisappear { isOpen = false }
        .accessibilityRepresentation {
            Picker(title, selection: $choice) { ForEach(choices, id: \.self) { Text($0.name).tag($0) } }
        }
    }

    private var list: DropdownList {
        DropdownList(
            choices: choices.map { .init(name: $0.name, mark: AnyView(mark($0))) },
            picked: choices.firstIndex(of: choice) ?? 0,
            pick: { choice = choices[$0] },
            close: { isOpen = false })
    }
}
