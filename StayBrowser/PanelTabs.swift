import UIKit
import WebKit

extension Panel {
    var tabLayout: Int { min(2, max(0, browser.defaults.integer(forKey: "tabLayout"))) }
    func tabNumber(_ key: String, _ fallback: Int, _ low: Int, _ high: Int) -> Int {
        min(high, max(low, browser.defaults.object(forKey: key) == nil ? fallback : browser.defaults.integer(forKey: key)))
    }
    var tabContrast: Bool { browser.defaults.bool(forKey: "tabContrast") }
    var tabDomains: Bool { browser.defaults.object(forKey: "tabDomains") == nil || browser.defaults.bool(forKey: "tabDomains") }
    var tabPreviews: Bool { browser.defaults.object(forKey: "tabPreviews") == nil || browser.defaults.bool(forKey: "tabPreviews") }
    func tabIcon(_ symbol: String, _ label: String, action: @escaping () -> Void) -> UIButton {
        let b = UIButton(type: .system)
        b.setImage(UIImage(systemName: symbol), for: .normal); b.tintColor = .white
        b.accessibilityLabel = label
        b.widthAnchor.constraint(equalToConstant: 44).isActive = true
        b.heightAnchor.constraint(equalToConstant: 44).isActive = true
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return b
    }
    func styleTabSegment(_ control: UISegmentedControl) {
        control.backgroundColor = UIColor(white: 0.18, alpha: 1)
        control.selectedSegmentTintColor = .white
        control.setTitleTextAttributes([.foregroundColor: UIColor.white, .font: UIFont.systemFont(ofSize: 15, weight: .medium)], for: .normal)
        control.setTitleTextAttributes([.foregroundColor: UIColor.black, .font: UIFont.boldSystemFont(ofSize: 15)], for: .selected)
    }
    func tabBarRow(_ buttons: [UIButton], in bar: UIStackView) {
        let r = UIStackView(arrangedSubviews: buttons); r.spacing = 8; r.distribution = .fillEqually
        bar.addArrangedSubview(r)
    }
    func renderTabs() {
        let mode = privateTabsOnly ?? browser.currentIsPrivate
        privateTabsOnly = mode
        let groups = browser.storage.loadGroups()
        let count = browser.tabRecords.filter { browser.privateTabIDs.contains($0.id) == mode }.count
        if !liveSearchRefresh {
        let title = UILabel(); title.text = mode ? "Private tabs · \(count)" : "Tabs · \(count)"
        title.font = .boldSystemFont(ofSize: 22); title.textColor = .white
        tabHeader.addArrangedSubview(title)
        let selector = UISegmentedControl(items: ["Normal", "Private"])
        selector.selectedSegmentIndex = mode ? 1 : 0
        selector.addAction(UIAction { [weak self, weak selector] _ in self?.privateTabsOnly = selector?.selectedSegmentIndex == 1; self?.render() }, for: .valueChanged)
        styleTabSegment(selector); tabHeader.addArrangedSubview(selector)
        let layout = UISegmentedControl(items: ["Grid", "Large", "List"])
        layout.selectedSegmentIndex = tabLayout
        layout.addAction(UIAction { [weak self, weak layout] _ in
            guard let s = self else { return }; s.browser.defaults.set(layout?.selectedSegmentIndex ?? 0, forKey: "tabLayout"); s.render()
        }, for: .valueChanged)
        styleTabSegment(layout); tabHeader.addArrangedSubview(layout)
        let search = UISearchBar(); search.searchBarStyle = .minimal; search.overrideUserInterfaceStyle = .dark; search.placeholder = "Search tabs"; search.text = tabQuery
        search.searchTextField.clearButtonMode = .always
        search.searchTextField.addAction(UIAction { [weak self, weak search] _ in
            self?.tabQuery = search?.text ?? ""; self?.refreshSearchResults()
        }, for: .editingChanged)
        search.searchTextField.addAction(UIAction { [weak search] _ in search?.resignFirstResponder() }, for: .editingDidEndOnExit)
        tabHeader.addArrangedSubview(search)
        let manage = button("Manage tabs", "ellipsis") {}
        manage.menu = UIMenu(children: [
            UIAction(title: tabReordering ? "Finish reordering" : "Reorder tabs", image: UIImage(systemName: "arrow.up.arrow.down")) { [weak self] _ in self?.tabReordering.toggle(); self?.render() },
            UIAction(title: "Close all unpinned", attributes: .destructive) { [weak self] _ in self?.confirmBulkClose(mode, except: nil) },
            UIAction(title: "Close other unpinned", attributes: .destructive) { [weak self] _ in
                guard let s = self, s.browser.currentIsPrivate == mode else { return }; s.confirmBulkClose(mode, except: s.browser.tabRecords[s.browser.selected].id)
            }
        ]); manage.showsMenuAsPrimaryAction = true
        if !mode {
            let recent = button("Closed", "clock.arrow.circlepath") { [weak self] in self?.closedOnly = true; self?.render() }
            if browser.defaults.bool(forKey: "expandedTabHeader") { tabHeader.addArrangedSubview(manage); tabHeader.addArrangedSubview(recent) }
            else { tabBarRow([manage, recent], in: tabHeader) }
            let group = groups.first { $0.id == tabGroupFilter }
            let filter = button(ungroupedTabsOnly ? "Ungrouped" : group?.name ?? "All groups", "folder") {}
            var actions = [UIAction(title: "All groups") { [weak self] _ in self?.tabGroupFilter = nil; self?.ungroupedTabsOnly = false; self?.render() },
                           UIAction(title: "Ungrouped") { [weak self] _ in self?.tabGroupFilter = nil; self?.ungroupedTabsOnly = true; self?.render() }]
            for g in groups { actions.append(UIAction(title: g.name + " (\(browser.tabRecords.filter { $0.groupID == g.id }.count))", image: UIImage(systemName: g.icon)) { [weak self] _ in self?.tabGroupFilter = g.id; self?.ungroupedTabsOnly = false; self?.render() }) }
            filter.menu = UIMenu(children: actions); filter.showsMenuAsPrimaryAction = true
            tabBarRow([filter, button(group == nil ? "New group" : "Group options", "ellipsis") { [weak self] in
                guard let s = self else { return }; if let g = group { s.groupOptions(g) } else { s.editTabGroup(nil) }
            }], in: tabHeader)
            if group != nil { tabHeader.addArrangedSubview(button("New group", "folder.badge.plus") { [weak self] in self?.editTabGroup(nil) }) }
        } else {
            tabBarRow([manage, button("Close private", "trash") { [weak self] in self?.confirmClosePrivateTabs() }], in: tabHeader)
        }
        tabBarRow([button("New tab", "plus") { [weak self] in
            guard let s = self else { return }
            if mode { s.browser.newPrivateTab() } else { s.browser.addTab(s.browser.home); s.browser.tabRecords[s.browser.selected].groupID = s.tabGroupFilter; s.browser.persistSession() }
            s.dismiss(animated: true)
        }, button("Done", "checkmark") { [weak self] in self?.dismiss(animated: true) }], in: tabFooter)
        }
        let visible = browser.tabRecords.indices.filter { i in
            let r = browser.tabRecords[i]
            guard browser.privateTabIDs.contains(r.id) == mode else { return false }
            if !tabQuery.isEmpty && !(browser.tabName(i) + " " + browser.savedURLs[i]).localizedCaseInsensitiveContains(tabQuery) { return false }
            if mode { return true }
            if let filter = tabGroupFilter { return r.groupID == filter }
            return !ungroupedTabsOnly || !groups.contains { $0.id == r.groupID }
        }
        tabDropTargets = nil
        if !mode && tabQuery.isEmpty {
            let targets = UIStackView(); targets.axis = .vertical; targets.spacing = 6; targets.isHidden = !tabDragActive; tabDropTargets = targets
            let label = UILabel(); label.text = "Drop onto a group"; label.textColor = .white; targets.addArrangedSubview(label)
            let ungrouped = TabReorderRow(id: UUID(), title: "Ungrouped"); ungrouped.interactions.filter { $0 is UIDragInteraction }.forEach { ungrouped.removeInteraction($0) }; ungrouped.accepts = { [weak self] id in self?.browser.privateTabIDs.contains(id) == false }; ungrouped.onMove = { [weak self] id, _ in guard let s = self, let i = s.browser.tabRecords.firstIndex(where: { $0.id == id }) else { return }; s.browser.tabRecords[i].groupID = nil; s.browser.persistSession(); s.render() }; targets.addArrangedSubview(ungrouped)
            for group in groups {
                let target = TabReorderRow(id: group.id, title: group.name)
                target.interactions.filter { $0 is UIDragInteraction }.forEach { target.removeInteraction($0) }
                target.accepts = { [weak self] id in self?.browser.privateTabIDs.contains(id) == false }
                target.haptics = browser.defaults.bool(forKey: "tabDragHaptics")
                target.onMove = { [weak self] source, _ in
                    guard let s = self, !s.browser.privateTabIDs.contains(source), let i = s.browser.tabRecords.firstIndex(where: { $0.id == source }) else { return }
                    s.browser.tabRecords[i].groupID = group.id; s.browser.persistSession(); s.render()
                }
                targets.addArrangedSubview(target)
            }
            stack.addArrangedSubview(targets)
        }
        if visible.isEmpty { heading("No tabs"); return }
        if tabReordering { renderTabReorder(visible); return }
        for pinned in [true, false] {
            let indices = visible.filter { browser.tabRecords[$0].pinned == pinned }
            if indices.isEmpty { continue }
            heading(pinned ? "Pinned tabs" : "Other tabs")
            let columns = tabLayout == 0 && !(pinned && browser.defaults.bool(forKey: "widePinnedCards")) ? 2 : 1
            for offset in stride(from: 0, to: indices.count, by: columns) {
                let r = UIStackView(); r.spacing = CGFloat(tabNumber("tabSpacing", 8, 4, 20)); r.distribution = .fillEqually
                for index in indices[offset..<min(offset + columns, indices.count)] { r.addArrangedSubview(tabCard(index, privateMode: mode)) }
                if columns == 2 && r.arrangedSubviews.count == 1 { r.addArrangedSubview(UIView()) }
                stack.addArrangedSubview(r)
            }
        }
    }
    func tabCard(_ index: Int, privateMode: Bool) -> UIView {
        let web = browser.tabs[index], record = browser.tabRecords[index], id = record.id
        let title = browser.tabName(index)
        let compact = (tabLayout == 2 && browser.defaults.bool(forKey: "compactTabList")) || (record.pinned && browser.defaults.bool(forKey: "compactPinnedSection"))
        let card = UIStackView(); card.axis = .vertical; card.spacing = tabLayout == 2 && browser.defaults.bool(forKey: "compactTabList") ? 0 : 4
        card.isLayoutMarginsRelativeArrangement = true; card.layoutMargins = UIEdgeInsets(top: compact ? 2 : 4, left: 6, bottom: compact ? 2 : 8, right: 6)
        let shade = CGFloat(tabNumber("tabShade", 18, 8, 40)) / 100
        card.backgroundColor = UIColor(white: tabContrast ? 0.08 : shade, alpha: 1); card.layer.cornerRadius = 12
        card.layer.borderWidth = index == browser.selected ? 2 : (tabContrast ? 1 : 0)
        card.layer.borderColor = (index == browser.selected ? UIColor.white : UIColor.lightGray).cgColor
        let badge = UILabel(); badge.font = .boldSystemFont(ofSize: 12); badge.textColor = .white
        badge.text = [index == browser.selected ? "✓" : "", record.pinned ? "📌" : ""].filter { !$0.isEmpty }.joined(separator: " · ")
        badge.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let more = tabIcon("ellipsis", "Options for " + title) {}
        more.menu = UIMenu(children: [
            UIMenu(title: "Organize", children: [
                UIAction(title: "Rename") { [weak self] _ in self?.renameTab(id) },
                UIAction(title: record.pinned ? "Unpin" : "Pin") { [weak self] _ in
                    guard let s = self, let i = s.browser.tabRecords.firstIndex(where: { $0.id == id }) else { return }
                    s.browser.tabRecords[i].pinned.toggle(); s.browser.persistSession(); s.render()
                }
            ] + (privateMode ? [] : [UIAction(title: "Move to group") { [weak self] _ in self?.moveTabToGroup(id) }])),
            UIMenu(title: "Duplicate", children: [
                UIAction(title: "Foreground") { [weak self] _ in self?.browser.duplicateTab(id, background: false); self?.render() },
                UIAction(title: "Background") { [weak self] _ in self?.browser.duplicateTab(id, background: true); self?.render() }
            ]),
            UIMenu(title: "Close", children: [
                UIAction(title: "Close tab", attributes: .destructive) { [weak self] _ in self?.closeTabCard(id) },
                UIAction(title: "Close other unpinned", attributes: .destructive) { [weak self] _ in self?.confirmBulkClose(privateMode, except: id) }
            ])
        ]); more.showsMenuAsPrimaryAction = true
        let close = tabIcon("xmark.circle.fill", "Close " + title) { [weak self] in self?.closeTabCard(id) }
        let controls = UIStackView(arrangedSubviews: [badge, UIView(), more, close]); card.addArrangedSubview(controls)
        if tabLayout != 2 && tabPreviews && !compact {
            let preview = UIImageView(image: UIImage(systemName: "globe"))
            preview.backgroundColor = UIColor(white: 0.25, alpha: 1); preview.layer.cornerRadius = 6; preview.clipsToBounds = true
            preview.tintColor = .white; preview.contentMode = .scaleAspectFit
            preview.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            preview.heightAnchor.constraint(equalToConstant: CGFloat(tabNumber("tabHeight", 140, 80, 300)) * (tabLayout == 0 ? 1 : 1.5)).isActive = true
            preview.isUserInteractionEnabled = true; preview.accessibilityLabel = "Open " + title
            let tap = UITapGestureRecognizer(target: self, action: #selector(tabPreviewTap(_:)))
            preview.tag = index; preview.addGestureRecognizer(tap)
            // Options remain available through the ellipsis button.
            card.addArrangedSubview(preview)
            let config = WKSnapshotConfiguration(); config.snapshotWidth = NSNumber(value: tabLayout == 0 ? 320 : 640)
            web.takeSnapshot(with: config) { [weak preview] image, _ in
                guard let preview = preview, let image = image else { return }
                preview.image = image; preview.contentMode = .scaleAspectFill
            }
        }
        let label = UILabel(); label.text = title; label.textColor = .white
        label.font = .systemFont(ofSize: CGFloat(tabNumber("tabFont", 16, 12, 24)), weight: .semibold)
        label.numberOfLines = (compact || (tabLayout == 2 && browser.defaults.bool(forKey: "tabSingleLine"))) ? 1 : 2; label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.isUserInteractionEnabled = true; label.tag = index
        label.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tabPreviewTap(_:))))
        label.accessibilityTraits = .button
        if compact {
            controls.insertArrangedSubview(label, at: 1); controls.arrangedSubviews[2].isHidden = true
        } else if tabLayout == 2 && browser.defaults.bool(forKey: "tabListIcons") {
            let icon = UIImageView(image: UIImage(systemName: "globe")); icon.tintColor = .white; icon.widthAnchor.constraint(equalToConstant: 22).isActive = true; card.addArrangedSubview(UIStackView(arrangedSubviews: [icon,label]))
        } else { card.addArrangedSubview(label) }
        if tabDomains {
            let domain = UILabel(); domain.text = web.url?.host ?? URL(string: browser.savedURLs[index])?.host ?? ""
            domain.textColor = tabContrast ? .white : UIColor(white: 0.82, alpha: 1)
            domain.font = .systemFont(ofSize: 12); domain.lineBreakMode = .byTruncatingTail
            domain.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            card.addArrangedSubview(domain)
        }
        let wrapper = TabReorderRow(id: id, title: "", content: card)
        configureTabDrag(wrapper, id: id)
        wrapper.onMove = { [weak self] source, target in self?.browser.reorderTab(source, before: target); self?.render() }
        return wrapper
    }
    func configureTabDrag(_ row: TabReorderRow, id: UUID) {
        row.haptics = browser.defaults.bool(forKey: "tabDragHaptics")
        row.accepts = { [weak self] source in
            guard let s = self, source != id, let a = s.browser.tabRecords.first(where: { $0.id == source }), let b = s.browser.tabRecords.first(where: { $0.id == id }) else { return false }
            return a.pinned == b.pinned && s.browser.privateTabIDs.contains(source) == s.browser.privateTabIDs.contains(id)
        }
        row.onDrag = { [weak self] active in self?.tabDragActive = active; self?.tabDropTargets?.isHidden = !active }
    }
    @objc func tabPreviewTap(_ gesture: UITapGestureRecognizer) {
        guard let i = gesture.view?.tag, browser.tabRecords.indices.contains(i) else { return }
        openTabCard(browser.tabRecords[i].id)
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
        let a = UIAlertController(title: browser.tabName(i), message: nil, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Rename tab", style: .default) { [weak self] _ in self?.renameTab(id) })
        a.addAction(UIAlertAction(title: "Duplicate tab", style: .default) { [weak self] _ in self?.browser.duplicateTab(id, background: false); self?.render() })
        a.addAction(UIAlertAction(title: "Duplicate in background", style: .default) { [weak self] _ in self?.browser.duplicateTab(id, background: true); self?.render() })
        a.addAction(UIAlertAction(title: "Close other unpinned tabs", style: .destructive) { [weak self] _ in
            guard let s = self else { return }; s.confirmBulkClose(s.browser.privateTabIDs.contains(id), except: id)
        })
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
