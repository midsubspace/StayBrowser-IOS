import UIKit
import WebKit

extension Browser {
    func navigate(_ web: WKWebView, _ input: String) {
        let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let address = s.contains("://") ? s : "https://" + s
        guard let url = URL(string: address), let scheme = url.scheme, ["http","https"].contains(scheme.lowercased()), url.host != nil else { return }
        if let i = tabs.firstIndex(where: { $0 === web }) {
            if savedURLs[i] != url.absoluteString {
                tabRecords[i].scrollX = nil; tabRecords[i].scrollY = nil
                pendingScroll.removeValue(forKey: ObjectIdentifier(web))
            }
            savedURLs[i] = url.absoluteString
            persistSession()
        }
        captureReading(web)
        applyDesktopPreference(web,host:url.host)
        web.load(URLRequest(url: url))
    }
    func addTab(_ url: String? = nil, record: BrowserTabRecord? = nil, isPrivate: Bool = false, background: Bool = false) {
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
        let web = ClipboardPrototypeWebView(frame: .zero, configuration: config)
        web.browser = self
        web.uiDelegate = self
        web.navigationDelegate = self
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
                if !w.isLoading { s.applyReadingSize(w); s.applyWebsiteDarkMode(w) }
            }
        })
        titleObservations.append(web.observe(\.title, options: [.new]) { [weak self] observed, _ in
            DispatchQueue.main.async { [weak self, weak observed] in
                guard let s = self, let w = observed else { return }; s.recordHistoryTitle(w)
            }
        })
        if background && tabs.count > 1 {
            web.isHidden = true
            applyToolbarVisibility(toolbarVisible)
        } else {
            select(tabs.count - 1)
        }
        if !isPrivate, defaults.bool(forKey: "restoreSessionScroll"), let x = record?.scrollX, let y = record?.scrollY, x.isFinite, y.isFinite {
            pendingScroll[ObjectIdentifier(web)] = CGPoint(x: x, y: y)
        }
        var restoredNavigation = false
        if !isPrivate, let data = record?.interactionState,
           let state = try? NSKeyedUnarchiver.unarchivedObject(ofClasses: [NSData.self, NSDictionary.self, NSArray.self, NSString.self, NSNumber.self, NSURL.self], from: data) {
            web.interactionState = state
            restoredNavigation = web.backForwardList.currentItem?.url.absoluteString == tabRecord.url
        }
        if !restoredNavigation, let url = url { navigate(web, url) }
        persistSession()
    }
    func select(_ index: Int) {
        cancelAutoHide()
        if selected != index { clipboardPrototype.reset(); if tabs.indices.contains(selected){captureReading(current)};cancelPageTranslation() }
        selected = index
        applyToolbarVisibility(toolbarVisible)
        for (i, web) in tabs.enumerated() { web.isHidden = i != index }
        applyReadingSize(current)
        applyWebsiteDarkMode(current)
        updateChrome()
        persistSession()
    }
    func requestClose(_ index: Int, from presenter: UIViewController, completion: (() -> Void)? = nil) {
        guard tabRecords.indices.contains(index) else { return }
        let id = tabRecords[index].id
        guard tabRecords[index].pinned else { close(index); completion?(); return }
        let alert = UIAlertController(title: "Close pinned tab?", message: "This tab is pinned. Closing it will remove it from your open tabs.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Close tab", style: .destructive) { [weak self] _ in
            guard let s = self, let i = s.tabRecords.firstIndex(where: { $0.id == id }) else { return }
            s.close(i, allowPinned: true); completion?()
        })
        presenter.present(alert, animated: true)
    }
    func close(_ index: Int, allowPinned: Bool = false) {
        guard tabRecords.indices.contains(index), allowPinned || !tabRecords[index].pinned else { return }
        if index == selected { cancelPageTranslation() }
        rememberClosedTab(index)
        titleObservations.remove(at: index).invalidate()
        observations.remove(at: index).invalidate()
        captureReading(tabs[index])
        let removed = tabs.remove(at: index)
        let readingKey=ObjectIdentifier(removed)
        privateReadingPrefs.removeValue(forKey:readingKey);privateReadingPositions.removeValue(forKey:readingKey);pendingReading.removeValue(forKey:readingKey);readingExplicit.remove(readingKey);readingRestoring.remove(readingKey)
        privateAppearance.removeValue(forKey: ObjectIdentifier(removed))
        removed.stopLoading()
        removed.uiDelegate = nil
        removed.navigationDelegate = nil
        pendingScroll.removeValue(forKey: ObjectIdentifier(removed))
        removed.removeFromSuperview()
        savedURLs.remove(at: index)
        privateTabIDs.remove(tabRecords[index].id)
        tabRecords.remove(at: index)
        if privateTabIDs.isEmpty { privateDataStore = nil }
        selected = max(0, min(selected - (index < selected ? 1 : 0), tabs.count - 1))
        setToolbar(toolbarVisible)
        if tabs.isEmpty { addTab(home) } else { select(selected) }
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url, navigationAction.request.httpMethod == nil || navigationAction.request.httpMethod == "GET" {
            routeLink(url, source: webView, behavior: defaults.string(forKey: "popupBehavior") ?? "foreground")
        }
        return nil
    }
}
