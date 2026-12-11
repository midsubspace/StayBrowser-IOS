import UIKit
import WebKit

extension Panel {
    var markLayout: Int { tabNumber("markLayout", 2, 0, 2) }
    func markFlag(_ key: String) -> Bool { browser.defaults.object(forKey: key) == nil || browser.defaults.bool(forKey: key) }
    func renderBookmarkManager() {
        if !liveSearchRefresh {
        let title = UILabel(); title.text = markReordering ? "Reorder bookmarks" : "Bookmarks"; title.font = .boldSystemFont(ofSize: 24); title.textColor = .white
        tabHeader.addArrangedSubview(title)
        let modes = UISegmentedControl(items: ["All", "Folders", "Favorites", "History"])
        modes.selectedSegmentIndex = favoritesOnly ? 2 : foldersOnly ? 1 : 0
        styleTabSegment(modes)
        modes.addAction(UIAction { [weak self, weak modes] _ in
            guard let s = self else { return }; let i = modes?.selectedSegmentIndex ?? 0
            s.foldersOnly = i == 1; s.favoritesOnly = i == 2; s.historyOnly = i == 3; s.folder = ""; s.query = ""; s.render()
        }, for: .valueChanged)
        tabHeader.addArrangedSubview(modes)
        let search = UISearchBar(); search.searchBarStyle = .minimal; search.overrideUserInterfaceStyle = .dark
        search.placeholder = "Search bookmarks"; search.text = query
        search.searchTextField.clearButtonMode = .always
        search.searchTextField.addAction(UIAction { [weak self, weak search] _ in
            self?.query = search?.text ?? ""; self?.refreshSearchResults()
        }, for: .editingChanged)
        search.searchTextField.addAction(UIAction { [weak search] _ in search?.resignFirstResponder() }, for: .editingDidEndOnExit)
        tabHeader.addArrangedSubview(search)
        let layouts = UISegmentedControl(items: ["Grid", "Large", "List"]); layouts.selectedSegmentIndex = markLayout; styleTabSegment(layouts)
        layouts.addAction(UIAction { [weak self, weak layouts] _ in self?.browser.defaults.set(layouts?.selectedSegmentIndex ?? 2, forKey: "markLayout"); self?.render() }, for: .valueChanged)
        tabHeader.addArrangedSubview(layouts)
        let scope = UISegmentedControl(items: ["All folders","Current folder"]); scope.selectedSegmentIndex = browser.defaults.bool(forKey: "markSearchLocal") ? 1 : 0; styleTabSegment(scope)
        scope.addAction(UIAction { [weak self, weak scope] _ in self?.browser.defaults.set(scope?.selectedSegmentIndex == 1, forKey: "markSearchLocal"); self?.render() }, for: .valueChanged)
        if browser.defaults.bool(forKey: "expandedMarkHeader") { tabHeader.addArrangedSubview(scope) }
        if !favoritesOnly {
            let crumb = button(folder.isEmpty ? "Root" : "Root / " + folder, "folder") {}
            var paths = [""], current = ""
            for part in folder.split(separator: "/") { current += (current.isEmpty ? "" : "/") + String(part); paths.append(current) }
            crumb.menu = UIMenu(children: (paths + folders.filter { !paths.contains($0) }).map { p in UIAction(title: p.isEmpty ? "Root" : p) { [weak self] _ in self?.folder = p; self?.render() } })
            crumb.showsMenuAsPrimaryAction = true
            let parent = folder.split(separator: "/").dropLast().joined(separator: "/")
            let up = button("Parent", "arrow.up") { [weak self] in self?.folder = parent; self?.render() }
            if browser.defaults.bool(forKey: "expandedMarkHeader") { tabHeader.addArrangedSubview(up); tabHeader.addArrangedSubview(crumb) } else { tabBarRow([up, crumb], in: tabHeader) }
        }
        tabBarRow([button("Add", "plus") { [weak self] in self?.edit(nil, name: "", url: "") }, button("Folder", "folder.badge.plus") { [weak self] in self?.folderEdit() }], in: tabFooter)
        let manage = button("Manage", "ellipsis") {}
        manage.menu = UIMenu(children: [UIAction(title: markReordering ? "Finish reordering" : "Reorder items") { [weak self] _ in self?.markReordering.toggle(); self?.browser.defaults.set("Manual", forKey: "markSort"); self?.render() }, UIAction(title: browser.defaults.bool(forKey: "markSearchLocal") ? "Search all folders" : "Search current folder") { [weak self] _ in guard let s = self else { return }; s.browser.defaults.set(!s.browser.defaults.bool(forKey: "markSearchLocal"), forKey: "markSearchLocal"); s.render() }, UIMenu(title: "Sort", children: ["Manual","A–Z","Z–A","Newest","Oldest","Favorites","Domain","Count"].map { mode in UIAction(title: mode, state: markSort == mode ? .on : .off) { [weak self] _ in self?.browser.defaults.set(mode, forKey: "markSort"); self?.render() } })])
        manage.showsMenuAsPrimaryAction = true
        tabBarRow([manage, button("Done", "checkmark") { [weak self] in self?.dismiss(animated: true) }], in: tabFooter)
        }
        if markReordering { heading("Drag to reorder · Finish in Manage") }
        let local = browser.defaults.bool(forKey: "markSearchLocal")
        var cards: [UIView] = []
        if !favoritesOnly {
            for p in orderedFolders where query.isEmpty ? p.components(separatedBy: "/").dropLast().joined(separator: "/") == folder : p.localizedCaseInsensitiveContains(query) && (!local || p.components(separatedBy: "/").dropLast().joined(separator: "/") == folder) {
                let count = browser.bookmarks.filter { let f = $0.folder ?? ""; return f == p || f.hasPrefix(p + "/") }.count
                let sub = folders.filter { $0.split(separator: "/").dropLast().joined(separator: "/") == p }.count
                let card = markCard(title: p.components(separatedBy: "/").last ?? p, subtitle: markFlag("markCounts") ? "\(count) bookmarks · \(sub) folders" : "", icon: folderIcon(p), favorite: false, open: { [weak self] in guard let s = self, !s.markReordering else { return }; s.folder = p; s.foldersOnly = false; s.query = ""; s.render() }, options: { [weak self] in self?.folderOptions(p) }, menu: folderMenu(p))
                cards.append(bookmarkDragCard(card, item: "folder:" + p))
            }
        }
        var indices = Array(browser.bookmarks.indices)
        indices = orderedMarks(indices)
        for i in indices {
            let m = browser.bookmarks[i]
            if favoritesOnly && m.favorite != true { continue }
            if !favoritesOnly && query.isEmpty && (foldersOnly || (m.folder ?? "") != folder) { continue }
            if !query.isEmpty && local && (m.folder ?? "") != folder { continue }
            if !query.isEmpty && !(m.name + " " + m.url + " " + (m.folder ?? "")).localizedCaseInsensitiveContains(query) { continue }
            let card = markCard(title: m.name, subtitle: (markFlag("markDomains") ? (URL(string: m.url)?.host ?? m.url) : "") + (query.isEmpty ? "" : " · " + ((m.folder ?? "").isEmpty ? "Root" : m.folder ?? "")), icon: m.icon ?? "bookmark", favorite: m.favorite == true, open: { [weak self] in
                guard let s = self, !s.markReordering else { return }; s.openManagedLink(m.url, key: "bookmarkLinkBehavior")
            }, options: { [weak self] in self?.bookmarkOptions(i) }, menu: bookmarkMenu(i))
            cards.append(bookmarkDragCard(card, item: "mark:" + String(i)))
        }
        if !folder.isEmpty && query.isEmpty {
            let parent = folder.split(separator: "/").dropLast().joined(separator: "/")
            stack.addArrangedSubview(bookmarkDragCard(button("Move to parent", "arrow.up") { [weak self] in self?.folder = parent; self?.render() }, item: "destination:" + parent))
        }
        if cards.isEmpty { heading(query.isEmpty ? "No bookmarks or folders here" : "No matching bookmarks") }
        let columns = markLayout == 0 ? 2 : 1
        for offset in stride(from: 0, to: cards.count, by: columns) {
            let r = UIStackView(); r.distribution = .fillEqually; r.spacing = CGFloat(tabNumber("markSpacing", 8, 4, 20))
            for card in cards[offset..<min(offset + columns, cards.count)] { r.addArrangedSubview(card) }
            if columns == 2 && r.arrangedSubviews.count == 1 { r.addArrangedSubview(UIView()) }
            stack.addArrangedSubview(r)
        }
    }
    func markCard(title: String, subtitle: String, icon: String, favorite: Bool, open: @escaping () -> Void, options: @escaping () -> Void, menu: UIMenu? = nil) -> UIView {
        let card = UIStackView(); card.axis = .vertical; card.spacing = markLayout == 2 && browser.defaults.bool(forKey: "compactMarkList") ? 0 : 4
        card.isLayoutMarginsRelativeArrangement = true; card.layoutMargins = UIEdgeInsets(top: 6, left: 10, bottom: 8, right: 10)
        let contrast = browser.defaults.bool(forKey: "markContrast")
        card.backgroundColor = UIColor(white: contrast ? 0.08 : CGFloat(tabNumber("markShade", 18, 8, 40))/100, alpha: 1)
        card.layer.cornerRadius = 12; card.layer.borderWidth = contrast ? 1 : 0; card.layer.borderColor = UIColor.white.cgColor
        let symbol = UIImageView(image: UIImage(systemName: icon) ?? UIImage(systemName: "bookmark"))
        symbol.tintColor = .white; symbol.contentMode = .scaleAspectFit
        let size = CGFloat(tabNumber("markIcon", 24, 16, 40))
        symbol.widthAnchor.constraint(equalToConstant: size).isActive = true; symbol.heightAnchor.constraint(equalToConstant: size).isActive = true
        let badge = UILabel(); badge.text = favorite ? "★" : ""; badge.textColor = .white
        let more = tabIcon("ellipsis", "Options for " + title, action: menu == nil ? options : {})
        if let menu = menu { more.menu = menu; more.showsMenuAsPrimaryAction = true }
        if markReordering { badge.text = "↕" }
        let controls = UIStackView(arrangedSubviews: [symbol, badge, UIView(), more]); controls.alignment = .center; card.addArrangedSubview(controls)
        var c = UIButton.Configuration.plain(); c.title = title; c.baseForegroundColor = .white
        c.contentInsets = .zero
        let fontSize = CGFloat(tabNumber("markFont", 17, 12, 26))
        c.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var a = incoming; a.font = .systemFont(ofSize: fontSize, weight: .semibold); return a
        }
        let b = UIButton(configuration: c, primaryAction: UIAction { _ in open() })
        b.contentHorizontalAlignment = .leading; b.titleLabel?.numberOfLines = 2; b.titleLabel?.lineBreakMode = .byTruncatingTail
        b.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        if markLayout == 2 && browser.defaults.bool(forKey: "compactMarkList") { controls.insertArrangedSubview(b, at: 2); controls.arrangedSubviews[3].isHidden = true } else { card.addArrangedSubview(b) }
        if !subtitle.isEmpty {
            let l = UILabel(); l.text = subtitle; l.textColor = contrast ? .white : UIColor(white: 0.82, alpha: 1); l.font = .systemFont(ofSize: 12); l.lineBreakMode = .byTruncatingTail
            l.setContentCompressionResistancePriority(.defaultLow, for: .horizontal); card.addArrangedSubview(l)
        }
        if markLayout == 1 { card.heightAnchor.constraint(greaterThanOrEqualToConstant: 110).isActive = true }
        return card
    }
}
