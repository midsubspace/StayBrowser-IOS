import UIKit
import WebKit

extension Browser {
    var archivedTabs: [BrowserTabRecord] {
        get {
            guard let data = defaults.data(forKey: "startupArchive.v1"), let items = try? JSONDecoder().decode([BrowserTabRecord].self, from: data) else { return [] }
            return items.filter { BrowserStorage.validURL($0.url) }
        }
        set { if let data = try? JSONEncoder().encode(newValue) { defaults.set(data, forKey: "startupArchive.v1") } }
    }
    func recoverArchivedTab(_ id: UUID) {
        guard var r = archivedTabs.first(where: { $0.id == id }) else { return }
        if tabRecords.contains(where: { $0.id == r.id }) { r.id = UUID() }
        if !storage.loadGroups().contains(where: { $0.id == r.groupID }) { r.groupID = nil }
        addTab(r.url, record: r)
        archivedTabs = archivedTabs.filter { $0.id != id }
    }
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        if !tabs.isEmpty, webView === current { cancelPageTranslation() }
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if let point = pendingScroll.removeValue(forKey: ObjectIdentifier(webView)) { let scroll = webView.scrollView; let maxY = max(-scroll.adjustedContentInset.top, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom); let maxX = max(-scroll.adjustedContentInset.left, scroll.contentSize.width - scroll.bounds.width + scroll.adjustedContentInset.right); scroll.setContentOffset(CGPoint(x: min(maxX, max(-scroll.adjustedContentInset.left, point.x)), y: min(maxY, max(-scroll.adjustedContentInset.top, point.y))), animated: false) }
        applyWebsiteDarkMode(webView)
        applyWebsiteFont(webView)
        finishReadingNavigation(webView)
        autoTranslate(webView)
        recordHistoryTitle(webView)
        persistSession()
    }
}
extension Panel {
    func showArchivedTabs() {
        let a = UIAlertController(title: "Previous session", message: "Restore tabs excluded by startup preferences. Current tabs will remain open.", preferredStyle: .alert)
        let items = browser.archivedTabs
        if !items.isEmpty {
            a.addAction(UIAlertAction(title: "Restore all (\(items.count))", style: .default) { [weak self] _ in
                guard let s = self else { return }; for item in items { s.browser.recoverArchivedTab(item.id) }; s.render()
            })
            for item in items { a.addAction(UIAlertAction(title: item.customName ?? item.title ?? URL(string: item.url)?.host ?? item.url, style: .default) { [weak self] _ in self?.browser.recoverArchivedTab(item.id); self?.render() }) }
        }
        a.addAction(UIAlertAction(title: "Done", style: .cancel)); present(a, animated: true)
    }
}
