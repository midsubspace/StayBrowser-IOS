import UIKit
import WebKit

extension Browser {
    func routeLink(_ url: URL, source: WKWebView, behavior: String, presenter: UIViewController? = nil) {
        guard BrowserStorage.validURL(url.absoluteString) else { return }
        let privateMode = !source.configuration.websiteDataStore.isPersistent
        switch behavior {
        case "foreground": addTab(url.absoluteString, isPrivate: privateMode)
        case "background": addTab(url.absoluteString, isPrivate: privateMode, background: true)
        case "private": addTab(url.absoluteString, isPrivate: true)
        case "ask":
            let host = presenter ?? self
            guard host.presentedViewController == nil else { return }
            let a = UIAlertController(title: "Open link", message: url.host, preferredStyle: .alert)
            for (value, title) in [("current", "Current tab"), ("foreground", "New tab"), ("background", "Background tab"), ("private", "Private tab")] {
                a.addAction(UIAlertAction(title: title, style: .default) { [weak self, weak source] _ in
                    guard let s = self, let w = source else { return }; s.routeLink(url, source: w, behavior: value)
                })
            }
            a.addAction(UIAlertAction(title: "Cancel", style: .cancel)); host.present(a, animated: true)
        default: navigate(source, url.absoluteString)
        }
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard navigationAction.navigationType == .linkActivated, navigationAction.targetFrame?.isMainFrame == true,
              let url = navigationAction.request.url, BrowserStorage.validURL(url.absoluteString),
              navigationAction.request.httpMethod == nil || navigationAction.request.httpMethod == "GET" else { decisionHandler(.allow); return }
        let ordinary = defaults.string(forKey: "ordinaryLinkBehavior") ?? "current"
        let external = defaults.string(forKey: "externalLinkBehavior") ?? "current"
        let behavior = url.host != webView.url?.host && defaults.object(forKey: "externalLinkBehavior") != nil ? external : ordinary
        guard behavior != "current" else { decisionHandler(.allow); return }
        decisionHandler(.cancel); routeLink(url, source: webView, behavior: behavior)
    }
}
extension Panel {
    func openManagedLink(_ address: String, key: String) {
        guard let url = URL(string: address), BrowserStorage.validURL(address) else { return }
        let behavior = browser.defaults.string(forKey: key) ?? "current"
        let source = browser.current
        if behavior == "ask" { browser.routeLink(url, source: source, behavior: behavior, presenter: self) }
        else { browser.routeLink(url, source: source, behavior: behavior); dismiss(animated: true) }
    }
}
