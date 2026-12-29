import Flutter
import UIKit
import WebKit

@MainActor
final class HnLoginViewFactory: NSObject, @preconcurrency FlutterPlatformViewFactory {
    static let viewType = "hacki/hn-login"
    private let messenger: FlutterBinaryMessenger

    init(messenger: FlutterBinaryMessenger) {
        self.messenger = messenger
    }

    func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?)
        -> FlutterPlatformView
    {
        HnLoginView(frame: frame, id: viewId, messenger: messenger)
    }
}

@MainActor
private final class HnLoginView: NSObject, @preconcurrency FlutterPlatformView, WKNavigationDelegate {
    private static let host = "news.ycombinator.com"
    private let webView: WKWebView
    private let channel: FlutterMethodChannel
    private var pending: FlutterResult?

    init(frame: CGRect, id: Int64, messenger: FlutterBinaryMessenger) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        if #available(iOS 17.0, *) {
            configuration.websiteDataStore.proxyConfigurations =
                WKWebsiteDataStore.default().proxyConfigurations
        }
        webView = WKWebView(frame: frame, configuration: configuration)
        channel = FlutterMethodChannel(
            name: "\(HnLoginViewFactory.viewType)/\(id)",
            binaryMessenger: messenger
        )
        super.init()
        webView.navigationDelegate = self
        channel.setMethodCallHandler { [weak self] call, result in
            guard call.method == "login" else {
                result(FlutterMethodNotImplemented)
                return
            }
            guard let self else {
                result(nil)
                return
            }
            self.channel.setMethodCallHandler(nil)
            self.pending = result
            let url = URL(string: "https://\(Self.host)/login")!
            if self.webView.load(URLRequest(url: url)) == nil {
                self.fail()
            }
        }
    }

    deinit {
        MainActor.assumeIsolated {
            channel.setMethodCallHandler(nil)
            webView.navigationDelegate = nil
            webView.stopLoading()
            pending?(nil)
        }
    }

    func view() -> UIView {
        webView
    }

    private func isHackerNews(_ url: URL?) -> Bool {
        guard let url else { return false }
        return url.scheme?.lowercased() == "https" && url.host?.lowercased() == Self.host
            && (url.port ?? 443) == 443 && url.user == nil && url.password == nil
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async
        -> WKNavigationActionPolicy
    {
        guard let frame = action.targetFrame else { return .cancel }
        return !frame.isMainFrame || isHackerNews(action.request.url) ? .allow : .cancel
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async
        -> WKNavigationResponsePolicy
    {
        guard !response.isForMainFrame || isHackerNews(response.response.url) else {
            fail()
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard pending != nil, let url = webView.url, isHackerNews(url) else { return }
        webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
            guard let self, self.webView.url == url, !self.webView.isLoading else { return }
            if let cookie = cookies.first(where: {
                $0.name == "user" && !$0.value.isEmpty && $0.path == "/"
                    && ($0.domain == Self.host || $0.domain == ".\(Self.host)")
            }) {
                self.finish("user=\(cookie.value)")
            }
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if (error as? URLError)?.code != .cancelled { fail() }
    }

    func webView(
        _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        if (error as? URLError)?.code != .cancelled { fail() }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        fail()
    }

    private func fail() {
        finish(FlutterError(code: "HN_LOGIN_FAILED", message: "Login failed.", details: nil))
    }

    private func finish(_ value: Any) {
        guard let result = pending else { return }
        pending = nil
        result(value)
    }
}
