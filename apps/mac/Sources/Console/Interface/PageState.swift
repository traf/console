import SwiftUI

/// What a page tells the views on it. An object, so a change reaches only the views that ask: when an environment
/// value changes, SwiftUI checks every view on the page, which takes longer than a frame.
@MainActor @Observable
final class PageState {
    /// False as soon as the page starts to slide away. It stays where it went, so what's open on it closes by itself.
    var isShowing = true
    /// How tall the fade at its bottom is.
    var bottomFade = Theme.Space.edge
}

extension EnvironmentValues {
    /// The page a view is on. None outside the panel's pages.
    @Entry var page: PageState? = nil
}
