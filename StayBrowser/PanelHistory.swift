import UIKit
import WebKit

extension Panel {
    func historyHeading(_ title: String) {
        let l = UILabel(); l.text = title; l.textColor = .white; l.font = .boldSystemFont(ofSize: 24); tabHeader.addArrangedSubview(l)
    }
    func historyCard(_ title: String, detail: String, icon: String, open: @escaping () -> Void, options: @escaping () -> Void) {
        let row = UIStackView(); row.spacing = 8; row.alignment = .center
        row.isLayoutMarginsRelativeArrangement = true; row.layoutMargins = UIEdgeInsets(top: browser.defaults.bool(forKey: "compactHistoryRows") ? 2 : 8, left: 10, bottom: browser.defaults.bool(forKey: "compactHistoryRows") ? 2 : 8, right: 8)
        let contrast = browser.defaults.bool(forKey: "historyContrast")
        row.backgroundColor = UIColor(white: contrast ? 0.08 : CGFloat(tabNumber("historyShade", 18, 8, 40))/100, alpha: 1)
        row.layer.cornerRadius = 12; row.layer.borderWidth = contrast ? 1 : 0; row.layer.borderColor = UIColor.white.cgColor
        let symbol = UIImageView(image: UIImage(systemName: icon)); symbol.tintColor = .white; symbol.contentMode = .scaleAspectFit
        symbol.widthAnchor.constraint(equalToConstant: 24).isActive = true; row.addArrangedSubview(symbol)
        let labels = UIStackView(); labels.axis = .vertical; labels.spacing = 4
        var c = UIButton.Configuration.plain(); c.title = title; c.baseForegroundColor = .white; c.contentInsets = .zero
        let size = CGFloat(tabNumber("historyFont", 17, 12, 26))
        c.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in var a = incoming; a.font = .systemFont(ofSize: size, weight: .semibold); return a }
        let b = UIButton(configuration: c, primaryAction: UIAction { _ in open() })
        b.contentHorizontalAlignment = .leading; b.titleLabel?.numberOfLines = browser.defaults.bool(forKey: "compactHistoryRows") ? 1 : 2; b.titleLabel?.lineBreakMode = .byTruncatingTail
        b.setContentCompressionResistancePriority(.defaultLow, for: .horizontal); labels.addArrangedSubview(b)
        let l = UILabel(); l.text = detail; l.font = .systemFont(ofSize: 12); l.textColor = contrast ? .white : .lightGray; l.lineBreakMode = .byTruncatingTail
        l.setContentCompressionResistancePriority(.defaultLow, for: .horizontal); labels.addArrangedSubview(l)
        row.addArrangedSubview(labels); row.addArrangedSubview(tabIcon("ellipsis", "Options for " + title, action: options)); stack.addArrangedSubview(row)
    }
    func renderHistoryManager() {
        browser.pruneHistory(); if !liveSearchRefresh { historyHeading("History") }
        stack.spacing = CGFloat(tabNumber("historySpacing", 8, 4, 20))
        if !liveSearchRefresh {
        let search = UISearchBar(); search.searchBarStyle = .minimal; search.overrideUserInterfaceStyle = .dark; search.placeholder = "Search history"; search.text = historyQuery
        search.searchTextField.clearButtonMode = .always
        search.searchTextField.addAction(UIAction { [weak self, weak search] _ in
            self?.historyQuery = search?.text ?? ""; self?.refreshSearchResults()
        }, for: .editingChanged)
        search.searchTextField.addAction(UIAction { [weak search] _ in search?.resignFirstResponder() }, for: .editingDidEndOnExit)
        tabHeader.addArrangedSubview(search)
        let filter = UISegmentedControl(items: ["All", "Today", "7 days", "30 days"]); filter.selectedSegmentIndex = historyFilter; styleTabSegment(filter)
        filter.addAction(UIAction { [weak self, weak filter] _ in self?.historyFilter = filter?.selectedSegmentIndex ?? 0; self?.render() }, for: .valueChanged); tabHeader.addArrangedSubview(filter)
        if browser.defaults.bool(forKey: "expandedHistoryHeader") { let hint = UILabel(); hint.text = "Filter visits by date or search by title and address."; hint.textColor = .lightGray; hint.numberOfLines = 0; tabHeader.addArrangedSubview(hint) }
        tabBarRow([button("Bookmarks", "bookmark") { [weak self] in self?.historyOnly = false; self?.render() }, button("Done", "checkmark") { [weak self] in self?.dismiss(animated: true) }], in: tabFooter)
        if browser.historyMode != "never" { tabFooter.addArrangedSubview(button("Clear history", "trash") { [weak self] in self?.confirmHistoryDelete(nil) }) }
        }
        let dates = browser.defaults.dictionary(forKey: "historyDates") as? [String: Double] ?? [:]
        let titles = browser.historyTitles
        let calendar = Calendar.current
        let urls = (browser.defaults.stringArray(forKey: "history") ?? []).filter { url in
            if !historyQuery.isEmpty && !(url + " " + (titles[url] ?? "")).localizedCaseInsensitiveContains(historyQuery) { return false }
            guard historyFilter != 0 else { return true }
            guard let stamp = dates[url] else { return false }
            let d = Date(timeIntervalSince1970: stamp)
            if historyFilter == 1 { return calendar.isDateInToday(d) }
            return d >= (calendar.date(byAdding: .day, value: historyFilter == 2 ? -7 : -30, to: Date()) ?? Date())
        }.sorted { (dates[$0] ?? 0) > (dates[$1] ?? 0) }
        var previous = ""
        for url in urls {
            let date = dates[url].map { Date(timeIntervalSince1970: $0) }
            let group = date.map { calendar.isDateInToday($0) ? "Today" : calendar.isDateInYesterday($0) ? "Yesterday" : $0.formatted(date: .abbreviated, time: .omitted) } ?? "Unknown date"
            if previous != group { heading(group); previous = group }
            let host = URL(string: url)?.host ?? url
            historyCard(titles[url] ?? host, detail: host + (date.map { " · " + $0.formatted(date: .omitted, time: .shortened) } ?? ""), icon: "clock", open: { [weak self] in
                self?.openManagedLink(url, key: "historyLinkBehavior")
            }, options: { [weak self] in self?.historyOptions(url) })
        }
        if urls.isEmpty { heading("No matching history") }
    }
    func historyOptions(_ url: String) {
        let a = UIAlertController(title: browser.historyTitles[url] ?? URL(string: url)?.host ?? url, message: url, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Open in current tab", style: .default) { [weak self] _ in guard let s = self else { return }; s.browser.navigate(s.browser.current, url); s.dismiss(animated: true) })
        for mode in [false, true] {
            a.addAction(UIAlertAction(title: mode ? "Open in private tab" : "Open in new tab", style: .default) { [weak self] _ in guard let s = self else { return }; s.browser.addTab(url, isPrivate: mode || s.browser.currentIsPrivate); s.dismiss(animated: true) })
        }
        if browser.historyMode != "never" { a.addAction(UIAlertAction(title: "Delete entry", style: .destructive) { [weak self] _ in self?.confirmHistoryDelete(url) }) }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel)); present(a, animated: true)
    }
    func confirmHistoryDelete(_ url: String?) {
        let a = UIAlertController(title: url == nil ? "Clear all history?" : "Delete history entry?", message: nil, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in self?.browser.deleteHistory(url); self?.render() }); present(a, animated: true)
    }
    func renderClosedTabs() {
        historyHeading("Recently closed")
        tabBarRow([button("Back to tabs", "chevron.left") { [weak self] in self?.closedOnly = false; self?.render() }, button("Done", "checkmark") { [weak self] in self?.dismiss(animated: true) }], in: tabFooter)
        let items = browser.closedTabs
        if items.isEmpty { heading("No recently closed tabs"); return }
        tabHeader.addArrangedSubview(button("Restore last closed tab", "arrow.uturn.backward") { [weak self] in self?.restoreClosed(items[0].id) })
        tabFooter.addArrangedSubview(button("Clear recently closed", "trash") { [weak self] in
            guard let s = self else { return }; let a = UIAlertController(title: "Clear recently closed tabs?", message: nil, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "Cancel", style: .cancel)); a.addAction(UIAlertAction(title: "Clear", style: .destructive) { _ in s.browser.closedTabs = []; s.render() }); s.present(a, animated: true)
        })
        for item in items {
            let host = URL(string: item.record.url)?.host ?? item.record.url
            historyCard(item.record.title ?? host, detail: host + " · " + item.date.formatted(date: .abbreviated, time: .shortened), icon: item.record.pinned ? "pin.fill" : "clock.arrow.circlepath", open: { [weak self] in self?.restoreClosed(item.id) }, options: { [weak self] in
                guard let s = self else { return }; let a = UIAlertController(title: item.record.title ?? host, message: item.record.url, preferredStyle: .alert)
                a.addAction(UIAlertAction(title: "Restore", style: .default) { _ in s.restoreClosed(item.id) })
                a.addAction(UIAlertAction(title: "Remove", style: .destructive) { _ in s.browser.closedTabs = s.browser.closedTabs.filter { $0.id != item.id }; s.render() })
                a.addAction(UIAlertAction(title: "Cancel", style: .cancel)); s.present(a, animated: true)
            })
        }
    }
    func restoreClosed(_ id: UUID) { browser.restoreClosedTab(id); dismiss(animated: true) }
}
