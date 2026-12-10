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
    func addTab(_ url: String? = nil, record: BrowserTabRecord? = nil, isPrivate: Bool = false) {
        let config = WKWebViewConfiguration()
        let tabRecord = record ?? BrowserTabRecord(url: url ?? home)
        if isPrivate {
            if privateDataStore == nil { privateDataStore = .nonPersistent() }
            config.websiteDataStore = privateDataStore ?? .nonPersistent()
            privateTabIDs.insert(tabRecord.id)
        } else {
            config.websiteDataStore = .default()
        }
        config.allowsInlineMediaPlayback = true
        let web = WKWebView(frame: .zero, configuration: config)
        web.uiDelegate = self
        web.scrollView.panGestureRecognizer.addTarget(self, action: #selector(trackBrowserScroll(_:)))
        web.allowsBackForwardNavigationGestures = true
        web.translatesAutoresizingMaskIntoConstraints = false
        view.insertSubview(web, at: 0)
        NSLayoutConstraint.activate([web.leadingAnchor.constraint(equalTo: view.leadingAnchor), web.trailingAnchor.constraint(equalTo: view.trailingAnchor)])
        tabs.append(web)
        savedURLs.append(url ?? home)
        tabRecords.append(tabRecord)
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
        cancelAutoHide()
        selected = index
        applyToolbarVisibility(toolbarVisible)
        for (i, web) in tabs.enumerated() { web.isHidden = i != index }
        updateChrome()
        persistSession()
    }
    func close(_ index: Int) {
        observations.remove(at: index).invalidate()
        tabs.remove(at: index).removeFromSuperview()
        savedURLs.remove(at: index)
        privateTabIDs.remove(tabRecords[index].id)
        tabRecords.remove(at: index)
        if privateTabIDs.isEmpty { privateDataStore = nil }
        selected = max(0, min(selected - (index < selected ? 1 : 0), tabs.count - 1))
        setToolbar(toolbarVisible)
        if tabs.isEmpty { addTab(home) } else { select(selected) }
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url {
            let isPrivate = !webView.configuration.websiteDataStore.isPersistent
            addTab(url.absoluteString, isPrivate: isPrivate)
        }
        return nil
    }
}
