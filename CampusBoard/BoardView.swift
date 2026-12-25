import SafariServices
import SwiftUI
import WebKit

struct BoardView: View {
    private static let homepage = URL(string: "https://bupt-board.pages.dev/")!

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @StateObject private var board: BoardBrowser
    @State private var showsPushHelp = false
    init(initialTab: String? = "notice") {
        _board = StateObject(wrappedValue: BoardBrowser(homepage: Self.homepage, initialTab: initialTab))
    }

    var body: some View {
        VStack(spacing: 12) {
            CampusHeader(title: "北邮信息差", eyebrow: "BUPT · WEB") {
                HStack(spacing: 7) {
                    if board.canGoBack {
                        Button(action: board.goBack) { CampusRoundIcon(icon: "chevron.backward") }
                            .buttonStyle(.plain)
                            .accessibilityLabel("返回上一页")
                    }
                    boardMenu
                    Button { dismiss() } label: { CampusRoundIcon(icon: "xmark") }
                        .buttonStyle(.plain)
                        .accessibilityLabel("关闭校务页面")
                }
            }

            ZStack(alignment: .top) {
                CampusGlass(radius: 24)
                BoardWebView(webView: board.webView)
                    .accessibilityHidden(board.failure != nil)

                if let failure = board.failure {
                    VStack {
                        Spacer()
                        ContentUnavailableView {
                            Label("无法打开信息台", systemImage: "wifi.exclamationmark")
                        } description: {
                            Text(failure)
                        } actions: {
                            Button("重新加载", action: board.reload)
                                .buttonStyle(CampusActionStyle())
                            Button("在浏览器中打开", action: openWebsite)
                        }
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.background)
                } else if board.isLoading {
                    ProgressView(value: board.progress)
                        .accessibilityLabel("正在载入信息台")
                        .allowsHitTesting(false)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .overlay {
                RoundedRectangle(cornerRadius: 24)
                    .strokeBorder(.white.opacity(0.24))
                    .allowsHitTesting(false)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 4)
        .background { CampusBackdrop() }
        .sheet(item: $board.externalPage) { external in
            SafariPage(url: external.url).ignoresSafeArea()
        }
        .sheet(isPresented: $showsPushHelp) { SubscriptionHelp() }
        .alert("北邮信息差", isPresented: Binding {
            board.dialog != nil
        } set: { _ in }, presenting: board.dialog) { dialog in
            if dialog.canCancel {
                Button("取消", role: .cancel) { board.closeDialog(confirmed: false) }
            }
            Button("确定") { board.closeDialog(confirmed: true) }
        } message: { dialog in
            Text(dialog.message)
        }
    }

    private var boardMenu: some View {
        Menu {
            Button("回到首页", systemImage: "house", action: board.goHome)
            Button("重新加载", systemImage: "arrow.clockwise", action: board.reload)
            ShareLink(item: board.currentPage) {
                Label("分享链接", systemImage: "square.and.arrow.up")
            }
            Button("在浏览器中打开", systemImage: "safari", action: openWebsite)
            Button("订阅通知设置", systemImage: "bell") { showsPushHelp = true }
        } label: {
            CampusRoundIcon(icon: "ellipsis")
        }
        .menuIndicator(.hidden)
        .accessibilityLabel("信息台选项")
    }

    private func openWebsite() {
        openURL(board.currentPage)
    }
}

private struct BoardWebView: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }

    func updateUIView(_ uiView: WKWebView, context: Context) { }
}

private struct SafariPage: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) { }
}

@MainActor
private final class BoardBrowser: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    struct ExternalPage: Identifiable {
        let url: URL
        var id: URL { url }
    }

    struct Dialog {
        let message: String
        let canCancel: Bool
        let completion: (Bool) -> Void
    }

    let webView: WKWebView
    private let homepage: URL
    private var progressObservation: NSKeyValueObservation?
    private var backObservation: NSKeyValueObservation?
    private var activeNavigation: WKNavigation?
    private var initialTab: String?

    @Published private(set) var isLoading = true
    @Published private(set) var progress = 0.0
    @Published private(set) var canGoBack = false
    @Published private(set) var failure: String?
    @Published private(set) var currentPage: URL
    @Published var externalPage: ExternalPage?
    @Published private(set) var dialog: Dialog?

    init(homepage: URL, initialTab: String?) {
        self.homepage = homepage
        self.initialTab = initialTab
        currentPage = homepage
        let configuration = WKWebViewConfiguration()
        if let host = homepage.host, let script = Self.appearanceScript(host: host) {
            configuration.userContentController.addUserScript(script)
        }
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        progressObservation = webView.observe(\.estimatedProgress) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.progress = self?.webView.estimatedProgress ?? 0
            }
        }
        backObservation = webView.observe(\.canGoBack) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.canGoBack = self?.webView.canGoBack ?? false
            }
        }
        goHome()
    }

    private static func appearanceScript(host: String) -> WKUserScript? {
        guard let file = Bundle.main.url(forResource: "BoardAppearance", withExtension: "css"),
              let scriptFile = Bundle.main.url(forResource: "BoardAppearance", withExtension: "js"),
              let css = try? String(contentsOf: file, encoding: .utf8),
              let source = try? String(contentsOf: scriptFile, encoding: .utf8),
              let encoded = try? JSONEncoder().encode([host, css]),
              let arguments = String(data: encoded, encoding: .utf8) else { return nil }

        return WKUserScript(source: "(\(source))(\(arguments));", injectionTime: .atDocumentEnd,
                            forMainFrameOnly: true, in: WKContentWorld.world(name: "CampusAppearance"))
    }

    func goHome() {
        activeNavigation = webView.load(URLRequest(url: homepage))
    }

    func goBack() {
        activeNavigation = webView.goBack()
    }

    func reload() {
        activeNavigation = webView.load(URLRequest(url: currentPage, cachePolicy: .reloadIgnoringLocalCacheData))
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url else {
            decisionHandler(.cancel)
            return
        }

        if action.targetFrame?.isMainFrame == false || isBoardURL(url) || url.absoluteString == "about:blank" {
            decisionHandler(.allow)
            return
        }

        decisionHandler(.cancel)
        openExternal(url)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard action.targetFrame == nil, let url = action.request.url else { return nil }
        if isBoardURL(url) {
            activeNavigation = webView.load(action.request)
        } else {
            openExternal(url)
        }
        return nil
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        guard dialog == nil, frame.isMainFrame else {
            completionHandler()
            return
        }
        dialog = Dialog(message: message, canCancel: false) { _ in completionHandler() }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        guard dialog == nil, frame.isMainFrame else {
            completionHandler(false)
            return
        }
        dialog = Dialog(message: message, canCancel: true, completion: completionHandler)
    }

    func closeDialog(confirmed: Bool) {
        let pending = dialog
        dialog = nil
        pending?.completion(confirmed)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if response.isForMainFrame, let http = response.response as? HTTPURLResponse, http.statusCode >= 400 {
            isLoading = false
            failure = "网站返回 HTTP \(http.statusCode)。可以稍后重试。"
            decisionHandler(.cancel)
        } else {
            decisionHandler(.allow)
        }
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        activeNavigation = navigation
        failure = nil
        isLoading = true
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        if let url = webView.url, isBoardURL(url) { currentPage = url }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard navigation === activeNavigation else { return }
        isLoading = false
        if let tab = initialTab, let url = webView.url, isBoardURL(url), url.path == "/" || url.path.isEmpty {
            initialTab = nil
            webView.callAsyncJavaScript(
                """
                for (let attempt = 0; attempt < 10; attempt++) {
                    if (document.body?.dataset.pg === tab) return;
                    const link = [...document.querySelectorAll('[data-t]')].find(el => el.dataset.t === tab);
                    if (link) { link.click(); return; }
                    await new Promise(resolve => setTimeout(resolve, 100));
                }
                """, arguments: ["tab": tab], in: nil, in: .defaultClient, completionHandler: nil)
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        showFailure(error, for: navigation)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        showFailure(error, for: navigation)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        isLoading = false
        failure = "网页进程已退出。请重新加载。"
    }

    private func showFailure(_ error: Error, for navigation: WKNavigation?) {
        guard navigation === activeNavigation else { return }
        isLoading = false
        let underlying = error as NSError
        guard underlying.domain != NSURLErrorDomain || underlying.code != NSURLErrorCancelled else { return }
        guard failure == nil else { return }
        failure = "\(error.localizedDescription) 请检查网络后重试。"
    }

    private func isBoardURL(_ url: URL) -> Bool {
        url.scheme == "https" && url.host == homepage.host && (url.port == nil || url.port == 443)
    }

    private func openExternal(_ url: URL) {
        switch url.scheme {
        case "http", "https": externalPage = ExternalPage(url: url)
        case "mailto", "tel": UIApplication.shared.open(url)
        default: break
        }
    }
}
