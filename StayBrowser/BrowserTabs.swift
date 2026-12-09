import UIKit
import WebKit

extension Browser {
    func navigate(_ web: WKWebView, _ input: String) {
        let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let address = s.contains("://") ? s : "https://" + s
        guard let url = URL(string: address), let scheme = url.scheme, ["http","https"].contains(scheme.lowercased()), url.host != nil else { return }
        if let i = tabs.firstIndex(where: { $0 === web }) {
            savedURLs[i] = url.absoluteString
            persistSession()
        }
        web.load(URLRequest(url: url))
    }
    func addTab(_ url: String? = nil, record: BrowserTabRecord? = nil) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        let web = WKWebView(frame: .zero, configuration: config)
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        web.translatesAutoresizingMaskIntoConstraints = false
        view.insertSubview(web, at: 0)
        NSLayoutConstraint.activate([web.topAnchor.constraint(equalTo: view.topAnchor), web.leadingAnchor.constraint(equalTo: view.leadingAnchor), web.trailingAnchor.constraint(equalTo: view.trailingAnchor)])
        tabs.append(web)
        savedURLs.append(url ?? home)
        tabRecords.append(record ?? BrowserTabRecord(url: url ?? home))
        observations.append(web.observe(\.url, options: [.new]) { [weak self] observed, _ in
            DispatchQueue.main.async { [weak self, weak observed] in
                guard let s = self, let w = observed else { return }
                s.recordURL(w)
                s.updateChrome()
            }
        })
        setToolbar(toolbarVisible)
        select(tabs.count - 1)
        if let url = url { navigate(web, url) }
        persistSession()
    }
    func select(_ index: Int) {
        selected = index
        for (i, web) in tabs.enumerated() { web.isHidden = i != index }
        updateChrome()
        persistSession()
    }
    func close(_ index: Int) {
        observations.remove(at: index).invalidate()
        tabs.remove(at: index).removeFromSuperview()
        savedURLs.remove(at: index)
        tabRecords.remove(at: index)
        selected = max(0, min(selected - (index < selected ? 1 : 0), tabs.count - 1))
        setToolbar(toolbarVisible)
        if tabs.isEmpty { addTab(home) } else { select(selected) }
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url { addTab(url.absoluteString) }
        return nil
    }
}
