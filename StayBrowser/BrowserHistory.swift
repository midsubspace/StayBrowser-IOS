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
    }
}
