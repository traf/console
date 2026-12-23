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
    @Environment(\.dismiss) private var dismiss
    @State private var page = Page.home
    /// The page beside home. It keeps showing while it slides away.
    @State private var side = Page.settings
    @State private var homeHeight: CGFloat = 0
    @State private var sideHeight: CGFloat = 0
    @State private var bottomFade = Theme.Space.edge
    @State private var sections: Sections

    init(utilities: [any Utility], login: Login, updater: Updater, guide: Guide, hotkey: Hotkey) {
        self.utilities = utilities
        self.login = login
        self.updater = updater
        self.guide = guide
        self.hotkey = hotkey
        _sections = State(initialValue: Sections(utilities.map(\.name)))
    }

    private var panelHeight: CGFloat { min(Theme.Size.header + pageHeight, Theme.Size.panelMaxHeight) }

    private var pageHeight: CGFloat { page == .home ? homeHeight : sideHeight }

    var body: some View {
        // The header floats over the scroll view with nothing behind it, like a native sheet's title bar. The
        // pages start below it and, once scrolled, fade out as they pass under it: the scroll view is masked
        // with a gradient across the header band (and across the bottom, taller while there's more to scroll to) instead of the system edge effect, which draws a visible band. Each page is
        // measured on its own and the stack takes the showing page's height, so settings is as short as its
        // content. Settings, or a row's items, pushes in from the trailing edge like a navigation stack page.
        ScrollView {
            ZStack(alignment: .top) {
                HomePage(utilities: utilities, sections: sections)
                    .environment(\.openItems, OpenItems { open(.items($0)) })
                    .padding([.horizontal, .bottom], Theme.Space.edge)
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.height
                    } action: {
                        resize($homeHeight, to: $0)
                    }
                    .offset(x: page == .home ? 0 : -Theme.Size.panel)
                    .allowsHitTesting(page == .home)
                    .environment(\.isPageShowing, page == .home)
                sidePage
                    .padding([.horizontal, .bottom], Theme.Space.edge)
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.height
                    } action: {
                        resize($sideHeight, to: $0)
                    }
                    .offset(x: page == .home ? Theme.Size.panel : 0)
                    .allowsHitTesting(page != .home)
                    .environment(\.isPageShowing, page != .home)
            }
            .frame(height: pageHeight, alignment: .top)
            .clipped()
            .animation(Theme.Motion.page, value: page)
            .environment(\.bottomFade, bottomFade)
        }
        .contentMargins(.top, Theme.Size.header, for: .scrollContent)
        .scrollPosition($sections.scroll)
        .onScrollGeometryChange(for: Sections.Reading.self) {
            Sections.Reading(
                offset: $0.contentOffset.y + $0.contentInsets.top,
                // The container is already without the header's inset.
                end: $0.contentSize.height - $0.containerSize.height,
                height: $0.containerSize.height)
        } action: { _, reading in
            sections.didScroll(reading)
            bottomFade = BottomFade.height(left: reading.end - reading.offset)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.never)
        .scrollEdgeEffectHidden(true, for: .vertical)
        .mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, Theme.Palette.mask], startPoint: .top, endPoint: .bottom)
                    .frame(height: Theme.Size.header)
                Theme.Palette.mask
                BottomFade.gradient.frame(height: bottomFade)
            }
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
            utilities.forEach { $0.panelDidOpen() }
        }
        .onDisappear {
            guide.closePanel = nil
            updater.panelDidClose()
            utilities.forEach { $0.panelDidClose() }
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
            SettingsPage(login: login, updater: updater, hotkey: hotkey)
        }
    }

    /// Looked up each time, so the page follows the row as it changes.
    private func entry(_ id: String) -> Ranking.Entry? {
        utilities.lazy.flatMap(\.rankings).flatMap(\.entries).first { $0.id == id }
    }

    private func open(_ next: Page) {
        if next != .home { side = next }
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
            .glass(Theme.Palette.panel, in: shape)
            .background(Backdrop())
            .clipShape(shape)
            .toggleColor()
            .windowAppearance()
    }
}
