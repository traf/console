import SwiftUI
import WebKit

/// A page this Mac serves, at the size of a desktop window but drawn small. Only for looking: it scrolls, but takes no
/// clicks, keeps nothing, and is gone with its popover.
struct PeekPage: View {
    private enum Status { case loading, shown, failed }

    let url: URL
    @State private var page: WebPage
    @State private var status = Status.loading

    init(url: URL) {
        self.url = url
        var configuration = WebPage.Configuration()
        configuration.websiteDataStore = .nonPersistent()
        // Console may use the camera for Mirror. A page it shows may not.
        configuration.deviceSensorAuthorization = .init(decision: .deny)
        _page = State(
            initialValue: WebPage(configuration: configuration, navigationDecider: StaysHome(port: url.port)))
    }

    var body: some View {
        let size = Theme.Size.peek, scale = Theme.Size.peekScale
        ZStack {
            WebView(page)
                .frame(width: size.width / scale, height: size.height / scale)
                .scaleEffect(scale)
                .frame(width: size.width, height: size.height)
                .opacity(status == .shown ? 1 : 0)
            switch status {
            case .loading: ProgressView().controlSize(.small)
            case .shown: EmptyView()
            case .failed:
                Text("Page didn’t load. Try it in your browser")
                    .font(Theme.Typeface.detail).foregroundStyle(.secondary)
            }
        }
        .frame(width: size.width, height: size.height)
        .animation(Theme.Motion.reading, value: status)
        .task {
            // A glance shouldn't make a sound.
            await page.setAllMediaPlaybackSuspended(true)
            do {
                // Some pages never finish, so it shows as soon as there's something to see.
                for try await event in page.load(url) where event == .committed { status = .shown }
            } catch {
                if !Task.isCancelled, status == .loading { status = .failed }
            }
        }
    }
}

/// Keeps a peek on the server it's of. Anywhere else, such as a sign-in, is for the browser.
struct StaysHome: WebPage.NavigationDeciding {
    let port: Int?

    func isHome(_ url: URL?) -> Bool {
        url?.scheme == "http" && url?.port == port && ["localhost", "127.0.0.1", "[::1]", "::1"].contains(url?.host())
    }

    /// What a page may show inside itself: web content, never a file or a link to another app.
    func isWeb(_ url: URL?) -> Bool { ["http", "https", "about", "blob", "data"].contains(url?.scheme) }

    func decidePolicy(
        for action: WebPage.NavigationAction, preferences: inout WebPage.NavigationPreferences
    ) async -> WKNavigationActionPolicy {
        // No new windows or downloads.
        guard let target = action.target, !action.shouldPerformDownload else { return .cancel }
        let url = action.request.url
        return (target.isMainFrame ? isHome(url) : isWeb(url)) ? .allow : .cancel
    }

    func decidePolicy(for response: WebPage.NavigationResponse) async -> WKNavigationResponsePolicy {
        response.canShowMimeType ? .allow : .cancel
    }
}
