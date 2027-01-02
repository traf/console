import ConsoleKit
import SwiftUI

/// The panel: a header over either the utilities or settings. It's as tall as the page showing, up to
/// `panelMaxHeight`, and the `MenuBarExtra` window fits itself to it. Appearing and disappearing bracket the
/// panel being open, which is when utilities sample live readings.
struct Root: View {
    enum Page: Equatable {
        case home, settings
        /// What a row on the home page is made of, by the row's ID.
        case items(String)
    }

    let utilities: [any Utility]
    let login: Login
    let updater: Updater
    let guide: Guide
    let hotkey: Hotkey
    let phone: Phone
    @Environment(\.dismiss) private var dismiss
    @State private var page = Page.home
    /// The page beside home. It keeps showing while it slides away.
    @State private var side = Page.settings
    @State private var homeHeight: CGFloat = 0
    @State private var sideHeight: CGFloat = 0
    @State private var sections: Sections
    /// The same ones as rows in settings, with the scrolling of the page beside home.
    @State private var rows: Sections

    init(utilities: [any Utility], login: Login, updater: Updater, guide: Guide, hotkey: Hotkey, phone: Phone) {
        self.utilities = utilities
        self.login = login
        self.updater = updater
        self.guide = guide
        self.hotkey = hotkey
        self.phone = phone
        let order = SectionOrder(utilities.map(\.name)) { name in
            utilities.contains { $0.name == name && $0.isEmpty }
        }
        _sections = State(initialValue: Sections(order))
        _rows = State(initialValue: Sections(order, gap: Theme.Size.line, includesHidden: true))
    }

    private var panelHeight: CGFloat { min(Theme.Size.header + pageHeight, Theme.Size.panelMaxHeight) }

    private var pageHeight: CGFloat { page == .home ? homeHeight : sideHeight }

    var body: some View {
        // Each page is measured on its own and the panel takes the showing page's height, so settings is as short as
        // its content. Settings, or a row's items, pushes in from the trailing edge like a navigation stack page.
        ZStack(alignment: .top) {
            PageScroll(
                position: $sections.scroll, isShowing: page == .home, away: -Theme.Size.panel,
                resize: { resize($homeHeight, to: $0) }, didScroll: sections.didScroll
            ) {
                HomePage(utilities: utilities, sections: sections, phone: phone) { open(.settings) }
                    .environment(\.openItems, OpenItems { open(.items($0)) })
            }
            PageScroll(
                position: $rows.scroll, isShowing: page != .home, away: Theme.Size.panel,
                resize: { resize($sideHeight, to: $0) }, didScroll: rows.didScroll
            ) { sidePage }
        }
        .overlay(alignment: .top) {
            Header(title: title, isHome: page == .home, back: page == .home ? nil : { open(.home) }, updater: updater) {
                open(page == .home ? .settings : .home)
            }
            .padding(Theme.Space.edge)
        }
        .frame(height: panelHeight)
        .panelFrame(padded: false)
        .onAppear {
            // The panel and the permission guide take turns; either would cover the other.
            guide.close()
            guide.closePanel = { dismiss() }
            Task { await login.refresh() }
            updater.panelDidOpen()
            for utility in utilities where sections.order.awake.contains(utility.name) { utility.panelDidOpen() }
        }
        .onDisappear {
            guide.closePanel = nil
            updater.panelDidClose()
            for utility in utilities where sections.order.awake.contains(utility.name) { utility.panelDidClose() }
        }
    }

    private var title: String {
        switch page {
        case .home: "Console"
        case .settings: "Settings"
        case .items(let id): entry(id)?.title ?? ""
        }
    }

    @ViewBuilder private var sidePage: some View {
        if case .items(let id) = side {
            if let entry = entry(id) {
                ItemsPage(
                    entry: entry,
                    notices: utilities.first { $0.rankings.contains { $0.entries.contains { $0.id == id } } }?.notices
                        ?? [])
            }
        } else {
            SettingsPage(login: login, updater: updater, hotkey: hotkey, sections: rows)
        }
    }

    /// Looked up each time, so the page follows the row as it changes.
    private func entry(_ id: String) -> Ranking.Entry? {
        utilities.lazy.flatMap(\.rankings).flatMap(\.entries).first { $0.id == id }
    }

    private func open(_ next: Page) {
        if next != .home {
            side = next
            rows.scroll.scrollTo(edge: .top)
        }
        page = next
    }

    /// A page's first measurement lands at once, so the panel opens at its size; later changes animate.
    private func resize(_ height: Binding<CGFloat>, to new: CGFloat) {
        guard height.wrappedValue > 0 else { height.wrappedValue = new; return }
        withAnimation(Theme.Motion.page) { height.wrappedValue = new }
    }
}

extension View {
    /// The panel's own frame: width, padding, the blurred desktop under its darkest glass, and corner. Shared by
    /// every floating panel. Pass `padded: false` when the content places its own padding, as the scroll view
    /// running edge to edge does.
    func panelFrame(padded: Bool = true, in shape: some InsettableShape = Theme.Shape.panel) -> some View {
        padding(padded ? Theme.Space.edge : 0)
            .frame(width: Theme.Size.panel, alignment: .topLeading)
            .modifier(PanelGlass(shape: shape))
            .background(Backdrop())
            .clipShape(shape)
            .toggleColor()
            .pickedLook()
            .windowAppearance()
    }
}

private struct PanelGlass<Outline: InsettableShape>: ViewModifier {
    let shape: Outline
    @Environment(\.look) private var look

    func body(content: Content) -> some View { content.glass(look.panel, in: shape) }
}
