import UIKit
import WebKit

extension Browser {
    func persistSession() {
        guard !restoring, !tabs.isEmpty, tabs.count == tabRecords.count, tabs.count == savedURLs.count, tabs.indices.contains(selected) else { return }
        for i in tabRecords.indices { tabRecords[i].url = savedURLs[i] }
        let regular = tabRecords.filter { !privateTabIDs.contains($0.id) }
        let selectedID = regular.contains { $0.id == tabRecords[selected].id } ? tabRecords[selected].id : regular.last?.id
        storage.saveSession(BrowserSessionRecord(tabs: regular, selectedID: selectedID))
        defaults.set(regular.map { $0.url }, forKey: "sessionURLs")
        defaults.set(regular.firstIndex { $0.id == selectedID } ?? 0, forKey: "sessionSelected")
    }
    @objc func saveOnBackground() { persistSession() }
    func recordURL(_ web: WKWebView) {
        guard let i = tabs.firstIndex(where: { $0 === web }), let url = web.url, let scheme = url.scheme, ["http", "https"].contains(scheme.lowercased()) else { return }
        savedURLs[i] = url.absoluteString
        if !restoring && !privateTabIDs.contains(tabRecords[i].id) {
            var history = defaults.stringArray(forKey: "history") ?? []
            history.removeAll { $0 == url.absoluteString }
            history.insert(url.absoluteString, at: 0)
            defaults.set(history, forKey: "history")
            var dates = defaults.dictionary(forKey: "historyDates") as? [String: Double] ?? [:]
            dates[url.absoluteString] = Date().timeIntervalSince1970
            defaults.set(dates, forKey: "historyDates")
            pruneHistory()
        }
        persistSession()
    }
}
