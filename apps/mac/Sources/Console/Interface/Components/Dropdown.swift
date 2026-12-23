import SwiftUI

/// How an open dropdown gets over its page, in Console's own style: macOS paints its menus in the system's color,
/// whatever Console's is.
private struct Dropdown {
    let source: Anchor<CGRect>
    let list: DropdownList
}

private struct DropdownKey: PreferenceKey {
    static var defaultValue: Dropdown? { nil }
    static func reduce(value: inout Dropdown?, nextValue: () -> Dropdown?) { value = value ?? nextValue() }
}

extension EnvironmentValues {
    /// False once the page has slid away. It's still there, so what's open on it closes by itself.
    @Entry var isPageShowing = true
}

extension View {
    /// Hands this one's list, while it's open, up to the page that shows it.
    func dropdown(_ list: DropdownList?) -> some View {
        anchorPreference(key: DropdownKey.self, value: .bounds) { source in
            list.map { Dropdown(source: source, list: $0) }
        }
    }

    /// Shows this page's open dropdown over it, centered on what opened it and in line with its end. A click elsewhere on the page closes it.
    func dropdowns() -> some View {
        overlayPreferenceValue(DropdownKey.self) { dropdown in
            GeometryReader { page in
                ZStack(alignment: .topLeading) {
                    if let dropdown {
                        let source = page[dropdown.source]
                        let x = min(source.maxX, page.size.width) - Theme.Size.dropdown
                        let y = source.midY - dropdown.list.height / 2
                        Color.clear.contentShape(Rectangle()).onTapGesture(perform: dropdown.list.close)
                        dropdown.list
                            .offset(x: max(x, 0), y: max(min(y, page.size.height - dropdown.list.height), 0))
                            .transition(.dropdown)
                    }
                }
                .animation(Theme.Motion.dropdown, value: dropdown == nil)
            }
        }
    }
}

extension AnyTransition {
    /// Springs out of the row's value, and is gone at once.
    fileprivate static var dropdown: AnyTransition {
        .asymmetric(
            insertion: .scale(scale: Theme.Motion.dropdownScale, anchor: .trailing).combined(with: .opacity),
            removal: .opacity.animation(Theme.Motion.press))
    }
}
