import UIKit
import WebKit

extension Panel {
    func renderTabs() {
        heading("Tabs · \(browser.tabs.count)")
        row([button("Done", "xmark") { [weak self] in self?.dismiss(animated: true) }, button("New tab", "plus") { [weak self] in
            guard let s = self else { return }
            s.browser.addTab(s.browser.home)
            s.browser.tabRecords[s.browser.selected].groupID = s.tabGroupFilter
            s.browser.persistSession(); s.dismiss(animated: true)
        }])
        renderTabGroups()
        let groups = browser.storage.loadGroups()
        let ordered = browser.tabs.indices.filter { browser.tabRecords[$0].pinned } + browser.tabs.indices.filter { !browser.tabRecords[$0].pinned }
        var previousPinned: Bool? = nil
        for index in ordered {
            let web = browser.tabs[index]
            let group = groups.first { $0.id == browser.tabRecords[index].groupID }
            if let filter = tabGroupFilter, group?.id != filter { continue }
            if ungroupedTabsOnly && group != nil { continue }
            let pinned = browser.tabRecords[index].pinned
            if previousPinned != pinned { heading(pinned ? "Pinned tabs" : "Other tabs"); previousPinned = pinned }
            let id = browser.tabRecords[index].id
            let title = web.title ?? web.url?.host ?? "New tab"
            let item = UIStackView()
            item.spacing = 8
            let open = button(title, index == browser.selected ? "checkmark.circle.fill" : "square") { [weak self] in
                guard let s = self, let i = s.browser.tabRecords.firstIndex(where: { $0.id == id }) else { return }
                s.browser.select(i); s.dismiss(animated: true)
            }
            open.accessibilityHint = web.url?.absoluteString
            item.addArrangedSubview(open)
            let close = button("", "xmark") { [weak self] in
                guard let s = self, let i = s.browser.tabRecords.firstIndex(where: { $0.id == id }) else { return }
                s.browser.requestClose(i, from: s) { [weak s] in s?.render() }
            }
            close.accessibilityLabel = "Close " + title
            close.widthAnchor.constraint(equalToConstant: 55).isActive = true
            item.addArrangedSubview(close)
            stack.addArrangedSubview(item)
            let url = UILabel()
            url.text = web.url?.absoluteString ?? browser.savedURLs[index]
            url.textColor = .lightGray
            url.font = .systemFont(ofSize: 12)
            url.numberOfLines = 2
            url.lineBreakMode = .byTruncatingMiddle
            stack.addArrangedSubview(url)
            stack.addArrangedSubview(button(pinned ? "Unpin tab" : "Pin tab", pinned ? "pin.slash" : "pin") { [weak self] in
                guard let s = self, let i = s.browser.tabRecords.firstIndex(where: { $0.id == id }) else { return }
                s.browser.tabRecords[i].pinned.toggle(); s.browser.persistSession(); s.render()
            })
            stack.addArrangedSubview(button(group?.name ?? "Ungrouped", group?.icon ?? "folder") { [weak self] in self?.moveTabToGroup(id) })
        }
    }
}
