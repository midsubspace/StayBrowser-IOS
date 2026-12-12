import UIKit
import WebKit

extension Browser {
    func persistSession() {
        guard !restoring, !tabs.isEmpty, tabs.count == tabRecords.count, tabs.count == savedURLs.count, tabs.indices.contains(selected) else { return }
        for i in tabRecords.indices {
            tabRecords[i].url = savedURLs[i]
            guard !privateTabIDs.contains(tabRecords[i].id) else { continue }
            let web = tabs[i]
            if !web.isLoading, web.backForwardList.currentItem?.url.absoluteString == savedURLs[i],
               let state = web.interactionState,
               let data = try? NSKeyedArchiver.archivedData(withRootObject: state, requiringSecureCoding: true),
               data.count <= 2_000_000 {
                tabRecords[i].interactionState = data
            }
            if defaults.bool(forKey: "restoreSessionScroll"), pendingScroll[ObjectIdentifier(tabs[i])] == nil, !tabs[i].isLoading, tabs[i].url?.absoluteString == savedURLs[i] {
                let p = tabs[i].scrollView.contentOffset
                tabRecords[i].scrollX = Double(p.x); tabRecords[i].scrollY = Double(p.y)
            }
        }
        let session = BrowserStorage.persistentSession(tabs: tabRecords, selectedID: tabRecords[selected].id, privateIDs: privateTabIDs)
        let regular = session.tabs
        let selectedID = session.selectedID
        storage.saveSession(session)
        defaults.set(regular.map { $0.url }, forKey: "sessionURLs")
        defaults.set(regular.firstIndex { $0.id == selectedID } ?? 0, forKey: "sessionSelected")
    }
    @objc func saveOnBackground() { if !tabs.isEmpty{captureReading(current)};persistSession() }
    func recordURL(_ web: WKWebView) {
        guard let i = tabs.firstIndex(where: { $0 === web }), let url = web.url, let scheme = url.scheme, ["http", "https"].contains(scheme.lowercased()) else { return }
        if savedURLs[i] != url.absoluteString { tabRecords[i].scrollX = nil; tabRecords[i].scrollY = nil; pendingScroll.removeValue(forKey: ObjectIdentifier(web)) }
        savedURLs[i] = url.absoluteString
        if !restoring && !privateTabIDs.contains(tabRecords[i].id) {
            var history = defaults.stringArray(forKey: "history") ?? []
            history.removeAll { $0 == url.absoluteString }
            history.insert(url.absoluteString, at: 0)
            defaults.set(history, forKey: "history")
            var dates = defaults.dictionary(forKey: "historyDates") as? [String: Double] ?? [:]
            dates[url.absoluteString] = Date().timeIntervalSince1970
            defaults.set(dates, forKey: "historyDates")
            recordHistoryTitle(web)
            pruneHistory()
        }
        persistSession()
    }
}
