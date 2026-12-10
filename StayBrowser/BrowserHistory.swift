import UIKit
import WebKit

extension Browser {
    func pruneHistory() {
        guard historyMode == "auto" else { return }
        let cutoff = Date().timeIntervalSince1970 - Double(historyDays) * 86400
        var dates = defaults.dictionary(forKey: "historyDates") as? [String: Double] ?? [:]
        let urls = (defaults.stringArray(forKey: "history") ?? []).filter { url in
            if dates[url] == nil { dates[url] = Date().timeIntervalSince1970 }
            return (dates[url] ?? 0) >= cutoff
        }
        defaults.set(urls, forKey: "history")
        defaults.set(dates.filter { $0.value >= cutoff }, forKey: "historyDates")
        let allowed = Set(urls)
        defaults.set(historyTitles.filter { allowed.contains($0.key) }, forKey: "historyTitles")
    }
    var historyTitles: [String: String] { defaults.dictionary(forKey: "historyTitles") as? [String: String] ?? [:] }
    func recordHistoryTitle(_ web: WKWebView) {
        guard let i = tabs.firstIndex(where: { $0 === web }), !privateTabIDs.contains(tabRecords[i].id),
              let url = web.url?.absoluteString, let title = web.title, !title.isEmpty else { return }
        tabRecords[i].title = title
        guard (defaults.stringArray(forKey: "history") ?? []).contains(url) else { return }
        var titles = historyTitles; titles[url] = title; defaults.set(titles, forKey: "historyTitles")
    }
    func deleteHistory(_ url: String? = nil) {
        guard historyMode != "never" else { return }
        if let url = url {
            defaults.set((defaults.stringArray(forKey: "history") ?? []).filter { $0 != url }, forKey: "history")
            var dates = defaults.dictionary(forKey: "historyDates") ?? [:]; dates.removeValue(forKey: url); defaults.set(dates, forKey: "historyDates")
            var titles = historyTitles; titles.removeValue(forKey: url); defaults.set(titles, forKey: "historyTitles")
        } else {
            for key in ["history", "historyDates", "historyTitles"] { defaults.removeObject(forKey: key) }
        }
    }
}
