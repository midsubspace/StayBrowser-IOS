import UIKit
import WebKit

extension Browser {
    func tabName(_ index: Int) -> String {
        let r = tabRecords[index]
        return r.customName ?? tabs[index].title ?? r.title ?? URL(string: savedURLs[index])?.host ?? "New tab"
    }
    func duplicateTab(_ id: UUID, background: Bool) {
        guard let i = tabRecords.firstIndex(where: { $0.id == id }) else { return }
        var r = tabRecords[i]; r.id = UUID(); r.pinned = false
        r.scrollX = nil; r.scrollY = nil
        r.url = tabs[i].url?.absoluteString ?? savedURLs[i]
        guard BrowserStorage.validURL(r.url) else { return }
        let offset = tabs[i].scrollView.contentOffset
        addTab(r.url, record: r, isPrivate: privateTabIDs.contains(id), background: background)
        if defaults.bool(forKey: "restoreTabScroll"), let web = tabs.last { pendingScroll[ObjectIdentifier(web)] = offset }
    }
    func reorderTab(_ id: UUID, before target: UUID) {
        guard id != target, let from = tabRecords.firstIndex(where: { $0.id == id }),
              let to = tabRecords.firstIndex(where: { $0.id == target }),
              privateTabIDs.contains(id) == privateTabIDs.contains(target),
              tabRecords[from].pinned == tabRecords[to].pinned else { return }
        let selectedID = tabRecords[selected].id
        func move<T>(_ values: inout [T]) { let item = values.remove(at: from); values.insert(item, at: to) }
        move(&tabs); move(&tabRecords); move(&savedURLs); move(&observations); move(&titleObservations)
        select(tabRecords.firstIndex(where: { $0.id == selectedID }) ?? 0)
    }
    func bulkClose(privateMode: Bool, except: UUID? = nil) {
        let ids = tabRecords.filter { privateTabIDs.contains($0.id) == privateMode && !$0.pinned && $0.id != except }.map { $0.id }
        for id in ids.reversed() { if let i = tabRecords.firstIndex(where: { $0.id == id }) { close(i) } }
    }
    func startupSession() -> BrowserSessionRecord {
        let session = storage.loadSession()
        let savedMode = defaults.string(forKey: "startupMode") ?? "restore"
        let mode = ["restore", "home", "pinned"].contains(savedMode) ? savedMode : "restore"
        if mode != "restore" {
            let excluded = session.tabs.filter { mode == "home" || !$0.pinned }
            if !excluded.isEmpty {
                var archive = archivedTabs
                for r in excluded where !archive.contains(where: { $0.id == r.id }) { archive.append(r) }
                archivedTabs = archive
            }
        }
        switch mode {
        case "home":
            let r = BrowserTabRecord(url: home)
            return BrowserSessionRecord(tabs: [r], selectedID: r.id)
        case "pinned":
            let pinned = session.tabs.filter { $0.pinned }
            return BrowserSessionRecord(tabs: pinned, selectedID: defaults.bool(forKey: "startupFirstTab") ? pinned.first?.id : (pinned.contains { $0.id == session.selectedID } ? session.selectedID : pinned.first?.id))
        default:
            if defaults.bool(forKey: "startupFirstTab") {
                return BrowserSessionRecord(tabs: session.tabs, selectedID: session.tabs.first?.id)
            }
            return session
        }
    }
}
