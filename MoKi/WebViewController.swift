import UIKit
import WebKit
import AVFoundation

final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {
    private let bridge = SystemBridge()
    private var loadingBundledPage = false
    private let retryButton: UIButton = {
        var config = UIButton.Configuration.filled()
        config.title = String(localized: "web.retry")
        config.baseBackgroundColor = UIColor(red: 1, green: 0.08, blue: 0.47, alpha: 1)
        let button = UIButton(configuration: config)
        button.isHidden = true
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
    }()
    private lazy var browser: WKWebView = {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = false
        config.allowsAirPlayForMediaPlayback = false
        config.mediaTypesRequiringUserActionForPlayback = []
        config.userContentController.addScriptMessageHandler(bridge, contentWorld: .page, name: "moki")
        let browser = WKWebView(frame: .zero, configuration: config)
        browser.allowsLinkPreview = false
        browser.navigationDelegate = self
        browser.uiDelegate = self
        browser.isOpaque = false
        browser.backgroundColor = UIColor(white: 32 / 255, alpha: 1)
        browser.scrollView.contentInsetAdjustmentBehavior = .never
        browser.scrollView.bounces = false
        browser.scrollView.showsVerticalScrollIndicator = false
        browser.allowsBackForwardNavigationGestures = false
        return browser
    }()

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func loadView() {
        view = browser
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        bridge.presenter = self
        browser.addSubview(retryButton)
        retryButton.addTarget(self, action: #selector(loadPage), for: .touchUpInside)
        NSLayoutConstraint.activate([
            retryButton.centerXAnchor.constraint(equalTo: browser.centerXAnchor),
            retryButton.centerYAnchor.constraint(equalTo: browser.centerYAnchor)
        ])
        loadPage()
    }

    @objc private func loadPage() {
        let scale = traitCollection.displayScale > 2 ? 3 : 2
        guard let entry = Bundle.main.url(forResource: "MoKi-\(scale)x", withExtension: "html"),
              let html = try? String(contentsOf: entry, encoding: .utf8),
              let pageURL = bridge.pageURL else {
            retryButton.isHidden = false
            return
        }
        retryButton.isHidden = true
        loadingBundledPage = true
        let page = html.replacingOccurrences(of: "<html>", with: "<html lang=\"\(bridge.language)\">")
        browser.loadSimulatedRequest(URLRequest(url: pageURL), responseHTML: page)
    }

    func send(_ name: String) {
        guard isViewLoaded, bridge.accepts(browser.url) else { return }
        browser.callAsyncJavaScript("window.receiveMoKiEvent?.({event:name})",
                                    arguments: ["name": name], in: nil, in: .page, completionHandler: nil)
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard loadingBundledPage, action.targetFrame?.isMainFrame == true,
              action.navigationType == .other, bridge.accepts(action.request.url) else {
            decisionHandler(.cancel)
            return
        }
        loadingBundledPage = false
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loadingBundledPage = false
        webView.evaluateJavaScript("window.moKiLoaded === true") { [weak self] value, error in
            guard let self = self else { return }
            guard !self.browser.isLoading else { return }
            self.retryButton.isHidden = error == nil && value as? Bool == true
        }
    }

    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        guard frame.isMainFrame, bridge.accepts(frame.request.url), bridge.accepts(webView.url),
              origin.host == bridge.pageURL?.host else {
            decisionHandler(.deny)
            return
        }
        let camera = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        let audio = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        decisionHandler(camera && audio ? .grant : .prompt)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        loadPage()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled { retryButton.isHidden = false }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        retryButton.isHidden = false
    }
}
