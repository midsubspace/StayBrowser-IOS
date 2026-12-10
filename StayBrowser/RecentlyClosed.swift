import UIKit
import WebKit

struct ClosedTab: Codable {
    var id = UUID()
    var record: BrowserTabRecord
    var date = Date()
}
extension Browser {
    var closedTabs: [ClosedTab] {
        get {
            guard let data = defaults.data(forKey: "recentlyClosed.v1"), let items = try? JSONDecoder().decode([ClosedTab].self, from: data) else { return [] }
            return items.filter { BrowserStorage.validURL($0.record.url) }
        }
        set {
            if let data = try? JSONEncoder().encode(Array(newValue.prefix(100))) { defaults.set(data, forKey: "recentlyClosed.v1") }
        }
    }
    func rememberClosedTab(_ index: Int) {
        var record = tabRecords[index]
        guard !privateTabIDs.contains(record.id) else { return }
        record.url = tabs[index].url?.absoluteString ?? savedURLs[index]
        guard BrowserStorage.validURL(record.url) else { return }
        record.title = tabs[index].title ?? record.title
        var items = closedTabs; items.insert(ClosedTab(record: record), at: 0); closedTabs = items
    }
    func restoreClosedTab(_ id: UUID) {
        guard let item = closedTabs.first(where: { $0.id == id }) else { return }
        var record = item.record; record.id = UUID()
        if !storage.loadGroups().contains(where: { $0.id == record.groupID }) { record.groupID = nil }
        addTab(record.url, record: record)
        closedTabs = closedTabs.filter { $0.id != id }
    }
}
