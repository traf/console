import ConsoleKit
import SwiftUI
import WebKit

/// A page at the size of a desktop window, drawn small. It scrolls, but takes no clicks, so nothing in it can be set off
/// by accident.
struct PeekPage: View {
    enum Status { case loading, shown, failed }

    let peek: Peek
    @State private var status = Status.loading
    /// Only once it's sure to be the row's own page.
    @State private var isThere = false

    var body: some View {
        ZStack {
            if isThere {
                WebPage(url: peek.url) { status = $0 }.opacity(status == .shown ? 1 : 0)
            }
            switch status {
            case .loading: ProgressView().controlSize(.small).edgeFade()
            case .shown: EmptyView()
            case .failed:
                Text("No page to show here. Try it in the browser")
                    .font(Theme.Typeface.title).foregroundStyle(.secondary)
            }
        }
        .frame(width: Theme.Size.peek.width, height: Theme.Size.peek.height - Theme.Size.line)
        .animation(Theme.Motion.reading, value: status)
        .task {
            isThere = await Task.detached(operation: peek.isThere).value
            if !isThere { status = .failed }
        }
    }
}

private struct WebPage: NSViewRepresentable {
    let url: URL
    let report: (PeekPage.Status) -> Void

    func makeCoordinator() -> Visit { Visit(url, report) }

    func makeNSView(context: Context) -> StillWebView {
        let configuration = WKWebViewConfiguration()
        // Nothing is kept: no cookies, no history, no cache.
        configuration.websiteDataStore = .nonPersistent()
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        let view = StillWebView(frame: .zero, configuration: configuration)
        view.pageZoom = Theme.Size.peekZoom
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.load(URLRequest(url: url))
        return view
    }

    func updateNSView(_ view: StillWebView, context: Context) {}

    static func dismantleNSView(_ view: StillWebView, coordinator: Visit) {
        coordinator.leave()
        view.stopLoading()
    }
}

/// Only for looking: it scrolls, and leaves clicks and drops alone.
private final class StillWebView: WKWebView {
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {}
    override func mouseDragged(with event: NSEvent) {}
    override func rightMouseDown(with event: NSEvent) {}
    override func otherMouseDown(with event: NSEvent) {}
    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { [] }
}

/// Follows a page as it loads, and turns down what a quick look has no use for: downloads, other apps, the camera.
private final class Visit: NSObject, WKNavigationDelegate, WKUIDelegate {
    private let home: String?
    private let port: Int?
    private let report: (PeekPage.Status) -> Void
    private var patience: Task<Void, Never>?
    /// Some pages never finish loading, so after this it shows what there is.
    private static let wait = Duration.seconds(2)

    init(_ url: URL, _ report: @escaping (PeekPage.Status) -> Void) {
        home = url.host()
        port = url.port
        self.report = report
    }

    /// On this Mac, by any of its names.
    private func isHere(_ host: String?) -> Bool {
        host == home || ["localhost", "127.0.0.1", "::1", "[::1]"].contains(host)
    }

    func leave() { patience?.cancel() }

    func webView(_ view: WKWebView, didCommit navigation: WKNavigation!) {
        patience?.cancel()
        patience = Task { [report] in
            try? await Task.sleep(for: Self.wait)
            if !Task.isCancelled { report(.shown) }
        }
    }

    func webView(_ view: WKWebView, didFinish navigation: WKNavigation!) {
        patience?.cancel()
        report(.shown)
    }

    func webView(_ view: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) { fail(error) }

    func webView(
        _ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error
    ) { fail(error) }

    func webViewWebContentProcessDidTerminate(_ view: WKWebView) {
        patience?.cancel()
        report(.failed)
    }

    /// A page that sends you on ends its first visit early, which isn't a failure.
    private func fail(_ error: any Error) {
        guard (error as? URLError)?.code != .cancelled else { return }
        patience?.cancel()
        report(.failed)
    }

    func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        // No new windows.
        guard let frame = action.targetFrame else { return .cancel }
        // A sign-in somewhere else is for the browser, and another port is another server. What a page shows inside itself
        // is its own.
        guard !frame.isMainFrame || isHere(action.request.url?.host()) && action.request.url?.port == port else {
            leave()
            report(.failed)
            return .cancel
        }
        return ["http", "https", "about", "blob", "data"].contains(action.request.url?.scheme ?? "") ? .allow : .cancel
    }

    func webView(
        _ view: WKWebView, decidePolicyFor response: WKNavigationResponse
    ) async -> WKNavigationResponsePolicy { response.canShowMIMEType ? .allow : .cancel }

    /// A dev server signs its own certificate. On this Mac that's fine; anywhere else it isn't.
    func webView(
        _ view: WKWebView, respondTo challenge: URLAuthenticationChallenge
    ) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        let space = challenge.protectionSpace
        guard space.authenticationMethod == NSURLAuthenticationMethodServerTrust, let trust = space.serverTrust,
            isHere(space.host)
        else { return (.performDefaultHandling, nil) }
        return (.useCredential, URLCredential(trust: trust))
    }

    /// Console may use the camera for Mirror. A page it shows may not.
    func webView(
        _ view: WKWebView, decideMediaCapturePermissionsFor origin: WKSecurityOrigin,
        initiatedBy frame: WKFrameInfo, type: WKMediaCaptureType
    ) async -> WKPermissionDecision { .deny }
}
