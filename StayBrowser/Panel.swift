import UIKit
import WebKit

final class Panel: UIViewController {
    unowned let browser: Browser
    let stack = UIStackView()
    let tabHeader = UIStackView()
    let tabFooter = UIStackView()
    var tabsOnly = false
    var tabQuery = ""
    var tabReordering = false
    var privateTabsOnly: Bool? = nil
    var tabGroupFilter: UUID? = nil
    var ungroupedTabsOnly = false
    var bookmarksOnly = false
    var settingsOnly = false
    var settingsCategory: String? = nil
    var brightnessOnly = false
    var quickOnly = false
    var quickEditing = false
    var quickTimer: Timer?
    deinit { quickTimer?.invalidate() }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if quickOnly && quickTimer == nil { render() }
    }
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        quickTimer?.invalidate(); quickTimer = nil
    }
    var folder = ""
    var query = ""
    var favoritesOnly = false
    var historyOnly = false
    var closedOnly = false
    var historyQuery = ""
    var historyFilter = 0
    var foldersOnly = false
    var sorted = false
    var folders: [String] {
        get { browser.defaults.stringArray(forKey: "folders") ?? [] }
        set { browser.defaults.set(newValue, forKey: "folders") }
    }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { browser.orientationMask }
    override var prefersStatusBarHidden: Bool { !browser.showStatus }
    init(browser: Browser) { self.browser = browser; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = brightnessOnly ? UIColor.black.withAlphaComponent(0.88) : .black
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        let shell = UIStackView(arrangedSubviews: [tabHeader, scroll, tabFooter])
        shell.axis = .vertical; shell.spacing = 8
        shell.translatesAutoresizingMaskIntoConstraints = false
        for bar in [tabHeader, tabFooter] { bar.axis = .vertical; bar.spacing = 6; bar.isHidden = true; bar.isLayoutMarginsRelativeArrangement = true; bar.layoutMargins = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12) }
        view.addSubview(shell)
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([shell.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8), shell.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor), shell.leadingAnchor.constraint(equalTo: view.leadingAnchor), shell.trailingAnchor.constraint(equalTo: view.trailingAnchor), stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor), stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -20), stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 20), stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -20), stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40)])
        render()
    }
    func button(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> UIButton {
        var c = UIButton.Configuration.filled()
        c.title = title
        c.image = UIImage(systemName: icon)
        c.imagePadding = 10
        c.baseBackgroundColor = UIColor(red: 0.045, green: 0.075, blue: 0.12, alpha: 1)
        c.baseForegroundColor = .white
        c.cornerStyle = .large
        c.contentInsets = NSDirectionalEdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14)
        let b = UIButton(configuration: c, primaryAction: UIAction { _ in action() })
        b.layer.cornerRadius = 12
        b.layer.borderWidth = 1
        b.layer.borderColor = UIColor.systemBlue.withAlphaComponent(0.25).cgColor
        b.contentHorizontalAlignment = .leading
        return b
    }
    func heading(_ title: String) {
        let l = UILabel()
        l.text = title
        l.font = .systemFont(ofSize: 23, weight: .bold)
        l.textColor = .white
        stack.addArrangedSubview(l)
    }
    func row(_ buttons: [UIButton]) {
        let r = UIStackView(arrangedSubviews: buttons)
        r.spacing = 8
        r.distribution = .fillEqually
        stack.addArrangedSubview(r)
    }
    func render() {
        quickTimer?.invalidate(); quickTimer = nil
        for v in stack.arrangedSubviews { stack.removeArrangedSubview(v); v.removeFromSuperview() }
        for bar in [tabHeader, tabFooter] {
            for child in bar.arrangedSubviews { bar.removeArrangedSubview(child); child.removeFromSuperview() }
            bar.isHidden = !(tabsOnly || bookmarksOnly || closedOnly)
        }
        stack.spacing = bookmarksOnly && !historyOnly ? CGFloat(tabNumber("markSpacing", 8, 4, 20)) : 12
        if closedOnly { renderClosedTabs(); return }
        if tabsOnly { renderTabs(); return }
        if bookmarksOnly && historyOnly { renderHistoryManager(); return }
        if bookmarksOnly && !historyOnly { renderBookmarkManager(); return }
        if quickOnly { renderQuick(); return }
        if brightnessOnly { renderBrightness(); return }
        if settingsOnly { renderSettings(); return }
        if !bookmarksOnly {
        heading(browser.currentIsPrivate ? "Stay Browser · Private" : "Stay Browser")
        stack.addArrangedSubview(button("Done", "xmark") { [weak self] in self?.dismiss(animated: true) })
        stack.addArrangedSubview(button("Quick controls", "switch.2") { [weak self] in self?.quickOnly = true; self?.render() })
        let field = UITextField()
        field.text = browser.current.url?.absoluteString ?? ""
        field.placeholder = "Search or enter address"
        field.textColor = .white
        field.backgroundColor = UIColor(white: 0.12, alpha: 1)
        field.borderStyle = .roundedRect
        field.keyboardType = .URL
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.heightAnchor.constraint(equalToConstant: 50).isActive = true
        stack.addArrangedSubview(field)
        stack.addArrangedSubview(button("Go", "arrow.right") { [weak self, weak field] in guard let s = self else { return }; s.browser.searchOrNavigate(field?.text ?? ""); s.dismiss(animated: true) })
        row([button("Back", "chevron.left") { [weak self] in self?.browser.current.goBack(); self?.dismiss(animated: true) }, button("Forward", "chevron.right") { [weak self] in self?.browser.current.goForward(); self?.dismiss(animated: true) }])
        row([button("Home", "house") { [weak self] in guard let s = self else { return }; s.browser.navigate(s.browser.current, s.browser.currentIsPrivate ? s.browser.searchPreferences.homepage(true) : s.browser.home); s.dismiss(animated: true) }, button("Refresh", "arrow.clockwise") { [weak self] in self?.browser.current.reload(); self?.dismiss(animated: true) }])
        stack.addArrangedSubview(button("Manage tabs", "square.on.square") { [weak self] in self?.tabsOnly = true; self?.render() })
        }
        if !bookmarksOnly {
            stack.addArrangedSubview(button("Manage bookmarks", "bookmark") { [weak self] in self?.bookmarksOnly = true; self?.render() })
        }
        heading("Bookmarks")
        if bookmarksOnly { stack.addArrangedSubview(button("Done", "xmark") { [weak self] in self?.dismiss(animated: true) }) }
        stack.addArrangedSubview(button("Bookmark current page", "star") { [weak self] in guard let s = self, let url = s.browser.current.url else { return }; s.edit(nil, name: "", url: url.absoluteString) })
        stack.addArrangedSubview(button("Add bookmark", "plus") { [weak self] in self?.edit(nil, name: "", url: "") })
        if bookmarksOnly {
            let modes = UISegmentedControl(items: ["All", "Folders", "Favorites", "History"])
            modes.selectedSegmentIndex = historyOnly ? 3 : favoritesOnly ? 2 : foldersOnly ? 1 : 0
            modes.selectedSegmentTintColor = UIColor.systemBlue
            modes.addAction(UIAction { [weak self, weak modes] _ in
                guard let s = self else { return }
                let i = modes?.selectedSegmentIndex ?? 0
                s.historyOnly = i == 3; s.favoritesOnly = i == 2; s.foldersOnly = i == 1; s.folder = ""; s.render()
            }, for: .valueChanged)
            stack.addArrangedSubview(modes)
            if historyOnly {
                browser.pruneHistory()
                for url in browser.defaults.stringArray(forKey: "history") ?? [] {
                    stack.addArrangedSubview(button(url, "clock") { [weak self] in guard let s = self else { return }; s.browser.navigate(s.browser.current, url); s.dismiss(animated: true) })
                }
                if browser.historyMode != "never" {
                    stack.addArrangedSubview(button("Clear history", "trash") { [weak self] in
                        guard let s = self else { return }
                        let a = UIAlertController(title: "Clear all history?", message: nil, preferredStyle: .alert)
                        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
                        a.addAction(UIAlertAction(title: "Clear", style: .destructive) { _ in s.browser.defaults.removeObject(forKey: "history"); s.browser.defaults.removeObject(forKey: "historyDates"); s.render() })
                        s.present(a, animated: true)
                    })
                }
                return
            }
            row([button(favoritesOnly ? "All" : "Favorites", "star") { [weak self] in self?.favoritesOnly.toggle(); self?.render() }, button("Sort", "arrow.up.arrow.down") { [weak self] in self?.sorted.toggle(); self?.render() }])
            let search = UITextField()
            search.placeholder = "Search bookmarks"
            search.text = query
            search.borderStyle = .roundedRect
            search.returnKeyType = .search
            search.heightAnchor.constraint(equalToConstant: 44).isActive = true
            search.addAction(UIAction { [weak self, weak search] _ in self?.query = search?.text ?? ""; self?.render() }, for: .editingDidEndOnExit)
            stack.addArrangedSubview(search)
            if !folder.isEmpty { stack.addArrangedSubview(button(folder, "chevron.left") { [weak self] in guard let s = self else { return }; s.folder = s.folder.components(separatedBy: "/").dropLast().joined(separator: "/"); s.render() }) }
            stack.addArrangedSubview(button("New folder", "folder.badge.plus") { [weak self] in self?.folderEdit() })
            if !favoritesOnly {
                for p in folders where p.components(separatedBy: "/").dropLast().joined(separator: "/") == folder {
                    row([button(p.components(separatedBy: "/").last ?? p, "folder") { [weak self] in self?.folder = p; self?.foldersOnly = false; self?.render() }, button("Options", "ellipsis") { [weak self] in self?.folderOptions(p) }])
                }
            }
        }
        var indices = Array(browser.bookmarks.indices)
        if sorted { indices.sort { browser.bookmarks[$0].name.localizedCaseInsensitiveCompare(browser.bookmarks[$1].name) == .orderedAscending } }
        for i in indices {
            let mark = browser.bookmarks[i]
            if bookmarksOnly {
                if foldersOnly { continue }
                if favoritesOnly && mark.favorite != true { continue }
                if !favoritesOnly && query.isEmpty && (mark.folder ?? "") != folder { continue }
                if !query.isEmpty && !(mark.name + " " + mark.url).localizedCaseInsensitiveContains(query) { continue }
            }
            let r = UIStackView()
            r.spacing = 8
            r.addArrangedSubview(button(mark.name, mark.icon ?? (mark.favorite == true ? "star.fill" : "bookmark")) { [weak self] in guard let s = self else { return }; s.browser.navigate(s.browser.current, mark.url); s.dismiss(animated: true) })
            let more = button("", "ellipsis") { [weak self] in self?.bookmarkOptions(i) }
            more.widthAnchor.constraint(equalToConstant: 55).isActive = true
            r.addArrangedSubview(more)
            stack.addArrangedSubview(r)
        }
        if bookmarksOnly { return }
        stack.addArrangedSubview(button("Settings", "gearshape") { [weak self] in self?.settingsOnly = true; self?.render() })
        stack.addArrangedSubview(button("Browsing history", "clock") { [weak self] in self?.bookmarksOnly = true; self?.historyOnly = true; self?.render() })
    }
    func changeHome() {
        let a = UIAlertController(title: "Homepage", message: nil, preferredStyle: .alert)
        a.addTextField { $0.text = self.browser.home; $0.keyboardType = .URL }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.addAction(UIAlertAction(title: "Save", style: .default) { [weak self, weak a] _ in if let u = a?.textFields?.first?.text, !u.isEmpty { self?.browser.defaults.set(u, forKey: "home") } })
        present(a, animated: true)
    }
}
