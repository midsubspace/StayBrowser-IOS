import UIKit
import WebKit

extension Panel {
    var tabLayout: Int { min(2, max(0, browser.defaults.integer(forKey: "tabLayout"))) }
    func tabBarRow(_ buttons: [UIButton], in bar: UIStackView) {
        let r = UIStackView(arrangedSubviews: buttons); r.spacing = 8; r.distribution = .fillEqually
        bar.addArrangedSubview(r)
    }
    func renderTabs() {
        let mode = privateTabsOnly ?? browser.currentIsPrivate
        privateTabsOnly = mode
        let groups = browser.storage.loadGroups()
        let count = browser.tabRecords.filter { browser.privateTabIDs.contains($0.id) == mode }.count
        let title = UILabel(); title.text = mode ? "Private tabs · \(count)" : "Tabs · \(count)"
        title.font = .boldSystemFont(ofSize: 22); title.textColor = mode ? .systemPurple : .white
        tabHeader.addArrangedSubview(title)
        let selector = UISegmentedControl(items: ["Normal", "Private"])
        selector.selectedSegmentIndex = mode ? 1 : 0
        selector.addAction(UIAction { [weak self, weak selector] _ in self?.privateTabsOnly = selector?.selectedSegmentIndex == 1; self?.render() }, for: .valueChanged)
        tabHeader.addArrangedSubview(selector)
        let layout = UISegmentedControl(items: ["Grid", "Large", "List"])
        layout.selectedSegmentIndex = tabLayout
        layout.addAction(UIAction { [weak self, weak layout] _ in
            guard let s = self else { return }; s.browser.defaults.set(layout?.selectedSegmentIndex ?? 0, forKey: "tabLayout"); s.render()
        }, for: .valueChanged)
        tabHeader.addArrangedSubview(layout)
        if !mode {
            let group = groups.first { $0.id == tabGroupFilter }
            let filter = button(ungroupedTabsOnly ? "Ungrouped" : group?.name ?? "All groups", "folder") {}
            var actions = [UIAction(title: "All groups") { [weak self] _ in self?.tabGroupFilter = nil; self?.ungroupedTabsOnly = false; self?.render() },
                           UIAction(title: "Ungrouped") { [weak self] _ in self?.tabGroupFilter = nil; self?.ungroupedTabsOnly = true; self?.render() }]
            for g in groups { actions.append(UIAction(title: g.name, image: UIImage(systemName: g.icon)) { [weak self] _ in self?.tabGroupFilter = g.id; self?.ungroupedTabsOnly = false; self?.render() }) }
            filter.menu = UIMenu(children: actions); filter.showsMenuAsPrimaryAction = true
            tabBarRow([filter, button(group == nil ? "New group" : "Group options", "ellipsis") { [weak self] in
                guard let s = self else { return }; if let g = group { s.groupOptions(g) } else { s.editTabGroup(nil) }
            }], in: tabHeader)
            if group != nil { tabHeader.addArrangedSubview(button("New group", "folder.badge.plus") { [weak self] in self?.editTabGroup(nil) }) }
        } else {
            tabHeader.addArrangedSubview(button("Close all private tabs", "trash") { [weak self] in self?.confirmClosePrivateTabs() })
        }
        tabBarRow([button("New tab", "plus") { [weak self] in
            guard let s = self else { return }
            if mode { s.browser.newPrivateTab() } else { s.browser.addTab(s.browser.home); s.browser.tabRecords[s.browser.selected].groupID = s.tabGroupFilter; s.browser.persistSession() }
            s.dismiss(animated: true)
        }, button("Done", "checkmark") { [weak self] in self?.dismiss(animated: true) }], in: tabFooter)
        let visible = browser.tabRecords.indices.filter { i in
            let r = browser.tabRecords[i]
            guard browser.privateTabIDs.contains(r.id) == mode else { return false }
            if mode { return true }
            if let filter = tabGroupFilter { return r.groupID == filter }
            return !ungroupedTabsOnly || !groups.contains { $0.id == r.groupID }
        }
        if visible.isEmpty { heading("No tabs"); return }
        for pinned in [true, false] {
            let indices = visible.filter { browser.tabRecords[$0].pinned == pinned }
            if indices.isEmpty { continue }
            heading(pinned ? "Pinned tabs" : "Other tabs")
            let columns = tabLayout == 0 ? 2 : 1
            for offset in stride(from: 0, to: indices.count, by: columns) {
                let r = UIStackView(); r.spacing = 10; r.distribution = .fillEqually
                for index in indices[offset..<min(offset + columns, indices.count)] { r.addArrangedSubview(tabCard(index, privateMode: mode)) }
                if columns == 2 && r.arrangedSubviews.count == 1 { r.addArrangedSubview(UIView()) }
                stack.addArrangedSubview(r)
            }
        }
    }
    func tabCard(_ index: Int, privateMode: Bool) -> UIView {
        let web = browser.tabs[index], record = browser.tabRecords[index], id = record.id
        let title = web.title ?? web.url?.host ?? "New tab"
        let card = UIStackView(); card.axis = .vertical; card.spacing = 5
        card.isLayoutMarginsRelativeArrangement = true; card.layoutMargins = UIEdgeInsets(top: 6, left: 6, bottom: 6, right: 6)
        card.backgroundColor = UIColor(white: 0.12, alpha: 1); card.layer.cornerRadius = 12
        card.layer.borderWidth = index == browser.selected ? 2 : 0
        card.layer.borderColor = (privateMode ? UIColor.systemPurple : UIColor.systemBlue).cgColor
        let open = button(title, record.pinned ? "pin.fill" : "globe") { [weak self] in self?.openTabCard(id) }
        open.titleLabel?.lineBreakMode = .byTruncatingTail
        open.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let close = UIButton(type: .system); close.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        close.tintColor = .white; close.accessibilityLabel = "Close " + title
        close.widthAnchor.constraint(equalToConstant: 44).isActive = true
        close.addAction(UIAction { [weak self] _ in self?.closeTabCard(id) }, for: .touchUpInside)
        let top = UIStackView(arrangedSubviews: [open, close]); card.addArrangedSubview(top)
        if tabLayout != 2 {
            let preview = UIButton(type: .system)
            preview.backgroundColor = UIColor(white: 0.18, alpha: 1); preview.layer.cornerRadius = 8; preview.clipsToBounds = true
            preview.setImage(UIImage(systemName: "globe"), for: .normal); preview.tintColor = .lightGray
            preview.imageView?.contentMode = .scaleAspectFill
            preview.heightAnchor.constraint(equalToConstant: tabLayout == 0 ? 150 : 260).isActive = true
            preview.accessibilityLabel = "Open " + title
            preview.addAction(UIAction { [weak self] _ in self?.openTabCard(id) }, for: .touchUpInside)
            card.addArrangedSubview(preview)
            let config = WKSnapshotConfiguration(); config.snapshotWidth = NSNumber(value: tabLayout == 0 ? 320 : 640)
            web.takeSnapshot(with: config) { [weak preview] image, _ in
                guard let preview = preview, let image = image else { return }
                preview.setImage(image.withRenderingMode(.alwaysOriginal), for: .normal)
            }
            let hold = UILongPressGestureRecognizer(target: self, action: #selector(tabCardHold(_:)))
            preview.tag = index; preview.addGestureRecognizer(hold)
        }
        let options = button("Options", "ellipsis") { [weak self] in self?.tabCardOptions(id) }
        card.addArrangedSubview(options)
        return card
    }
    @objc func tabCardHold(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, let i = gesture.view?.tag, browser.tabRecords.indices.contains(i) else { return }
        tabCardOptions(browser.tabRecords[i].id)
    }
    func openTabCard(_ id: UUID) {
        guard let i = browser.tabRecords.firstIndex(where: { $0.id == id }) else { return }
        browser.select(i); dismiss(animated: true)
    }
    func closeTabCard(_ id: UUID) {
        guard let i = browser.tabRecords.firstIndex(where: { $0.id == id }) else { return }
        browser.requestClose(i, from: self) { [weak self] in self?.render() }
    }
    func tabCardOptions(_ id: UUID) {
        guard let i = browser.tabRecords.firstIndex(where: { $0.id == id }) else { return }
        let a = UIAlertController(title: browser.tabs[i].title ?? "Tab options", message: nil, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: browser.tabRecords[i].pinned ? "Unpin" : "Pin", style: .default) { [weak self] _ in
            guard let s = self, let j = s.browser.tabRecords.firstIndex(where: { $0.id == id }) else { return }
            s.browser.tabRecords[j].pinned.toggle(); s.browser.persistSession(); s.render()
        })
        if !browser.privateTabIDs.contains(id) { a.addAction(UIAlertAction(title: "Move to group", style: .default) { [weak self] _ in self?.moveTabToGroup(id) }) }
        a.addAction(UIAlertAction(title: "Close tab", style: .destructive) { [weak self] _ in self?.closeTabCard(id) })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel)); present(a, animated: true)
    }
    func confirmClosePrivateTabs() {
        let a = UIAlertController(title: "Close all private tabs?", message: "Private browsing sessions will be discarded.", preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.addAction(UIAlertAction(title: "Close all", style: .destructive) { [weak self] _ in
            guard let s = self else { return }
            for i in s.browser.tabRecords.indices.reversed() where s.browser.privateTabIDs.contains(s.browser.tabRecords[i].id) { s.browser.close(i, allowPinned: true) }
            s.render()
        })
        present(a, animated: true)
    }
}
