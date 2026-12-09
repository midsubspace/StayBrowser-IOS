import UIKit
import WebKit

final class Browser: UIViewController, WKUIDelegate {
    struct Bookmark: Codable { var name: String; var url: String; var folder: String? = nil; var favorite: Bool? = nil; var icon: String? = nil }
    var tabs: [WKWebView] = []
    var selected = 0
    var savedURLs: [String] = []
    var restoring = false
    var showStatus: Bool { defaults.bool(forKey: "showStatus") }
    var historyMode: String { defaults.string(forKey: "historyMode") ?? "manual" }
    var historyDays: Int { max(1, defaults.object(forKey: "historyDays") as? Int ?? 30) }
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
    func persistSession() {
        guard !restoring, !tabs.isEmpty else { return }
        defaults.set(savedURLs, forKey: "sessionURLs")
        defaults.set(selected, forKey: "sessionSelected")
    }
    @objc func saveOnBackground() { persistSession() }
    func recordURL(_ web: WKWebView) {
        guard let i = tabs.firstIndex(where: { $0 === web }), let url = web.url, let scheme = url.scheme, ["http", "https"].contains(scheme.lowercased()) else { return }
        savedURLs[i] = url.absoluteString
        if !restoring {
            var history = defaults.stringArray(forKey: "history") ?? []
            history.removeAll { $0 == url.absoluteString }
            history.insert(url.absoluteString, at: 0)
            defaults.set(history, forKey: "history")
            var dates = defaults.dictionary(forKey: "historyDates") as? [String: Double] ?? [:]
            dates[url.absoluteString] = Date().timeIntervalSince1970
            defaults.set(dates, forKey: "historyDates")
            pruneHistory()
        }
        persistSession()
    }
    let chrome = UIStackView()
    let addressField = UITextField()
    let tabButton = UIButton(type: .system)
    let corner = UIView()
    var pageBottoms: [NSLayoutConstraint] = []
    var observations: [NSKeyValueObservation] = []
    var toolbarVisible: Bool { defaults.object(forKey: "toolbarVisible") as? Bool ?? true }
    func setToolbar(_ visible: Bool) {
        defaults.set(visible, forKey: "toolbarVisible")
        chrome.isHidden = !visible
        corner.isHidden = visible
        for c in pageBottoms { c.isActive = false }
        pageBottoms = tabs.map { $0.bottomAnchor.constraint(equalTo: visible ? chrome.topAnchor : view.bottomAnchor) }
        NSLayoutConstraint.activate(pageBottoms)
        updateChrome()
    }
    func updateChrome() {
        guard !tabs.isEmpty else { return }
        if !addressField.isFirstResponder { addressField.text = current.url?.absoluteString ?? "" }
        tabButton.setTitle(" \(tabs.count)", for: .normal)
    }
    @objc func goAddress() {
        navigate(current, addressField.text ?? "")
        addressField.resignFirstResponder()
    }
    func setupChrome() {
        chrome.axis = .vertical
        chrome.spacing = 6
        chrome.backgroundColor = UIColor(red: 0.025, green: 0.055, blue: 0.09, alpha: 1)
        chrome.isLayoutMarginsRelativeArrangement = true
        chrome.layoutMargins = UIEdgeInsets(top: 8, left: 12, bottom: 4, right: 12)
        chrome.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(chrome)
        NSLayoutConstraint.activate([chrome.leadingAnchor.constraint(equalTo: view.leadingAnchor), chrome.trailingAnchor.constraint(equalTo: view.trailingAnchor), chrome.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)])
        addressField.backgroundColor = UIColor(white: 0.18, alpha: 1)
        addressField.layer.cornerRadius = 20
        addressField.textColor = .white
        addressField.placeholder = "Website address"
        addressField.keyboardType = .URL
        addressField.autocapitalizationType = .none
        addressField.autocorrectionType = .no
        addressField.returnKeyType = .go
        addressField.clearButtonMode = .whileEditing
        addressField.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        addressField.leftViewMode = .always
        addressField.heightAnchor.constraint(equalToConstant: 44).isActive = true
        addressField.addTarget(self, action: #selector(goAddress), for: .editingDidEndOnExit)
        // URL field is in the menu.
        let row = UIStackView()
        row.distribution = .fillEqually
        row.heightAnchor.constraint(equalToConstant: 48).isActive = true
        func icon(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> UIButton {
            let b = UIButton(type: .system)
            b.tintColor = .white
            b.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 21)), for: .normal)
            b.accessibilityLabel = label
            b.addAction(UIAction { _ in action() }, for: .touchUpInside)
            return b
        }
        row.addArrangedSubview(icon("chevron.left", "Back") { [weak self] in self?.current.goBack() })
        row.addArrangedSubview(icon("chevron.right", "Forward") { [weak self] in self?.current.goForward() })
        let bookmarkButton = icon("bookmark", "Bookmarks") { [weak self] in self?.showBookmarks() }
        bookmarkButton.accessibilityHint = "Hold to bookmark the current page"
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(bookmarkCurrentPage(_:)))
        hold.minimumPressDuration = 0.5
        hold.cancelsTouchesInView = true
        bookmarkButton.addGestureRecognizer(hold)
        row.addArrangedSubview(bookmarkButton)
        tabButton.tintColor = .white
        tabButton.setImage(UIImage(systemName: "square.on.square"), for: .normal)
        tabButton.accessibilityLabel = "Tabs"
        tabButton.addAction(UIAction { [weak self] _ in self?.menu() }, for: .touchUpInside)
        row.addArrangedSubview(tabButton)
        let menuButton = icon("ellipsis", "Menu") { [weak self] in self?.menu() }
        menuButton.accessibilityHint = "Hold for configurable quick action"
        let menuHold = UILongPressGestureRecognizer(target: self, action: #selector(menuLongPress(_:)))
        menuHold.minimumPressDuration = 0.5
        menuHold.cancelsTouchesInView = true
        menuButton.addGestureRecognizer(menuHold)
        row.addArrangedSubview(menuButton)
        chrome.addArrangedSubview(row)
    }
    @objc func bookmarkCurrentPage(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, presentedViewController == nil, !tabs.isEmpty, let url = current.url else { return }
        let a = UIAlertController(title: "Bookmark current page", message: "Root is the default destination.", preferredStyle: .alert)
        a.addTextField { $0.text = ""; $0.placeholder = "Name" }
        a.addTextField { $0.text = url.absoluteString; $0.placeholder = "URL"; $0.keyboardType = .URL }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.addAction(UIAlertAction(title: "Save to Root", style: .default) { [weak self, weak a] _ in
            guard let s = self, let n = a?.textFields?[0].text, let u = a?.textFields?[1].text, !n.isEmpty, !u.isEmpty else { return }
            s.bookmarks.append(Bookmark(name: n, url: u)); s.save()
        })
        let folders = defaults.stringArray(forKey: "folders") ?? []
        if !folders.isEmpty {
            a.addAction(UIAlertAction(title: "Choose folder", style: .default) { [weak self, weak a] _ in
                guard let s = self, let n = a?.textFields?[0].text, let u = a?.textFields?[1].text, !n.isEmpty, !u.isEmpty else { return }
                let p = UIAlertController(title: "Save bookmark to folder", message: nil, preferredStyle: .alert)
                for folder in folders {
                    p.addAction(UIAlertAction(title: folder, style: .default) { _ in s.bookmarks.append(Bookmark(name: n, url: u, folder: folder)); s.save() })
                }
                p.addAction(UIAlertAction(title: "Cancel", style: .cancel))
                s.present(p, animated: true)
            })
        }
        present(a, animated: true)
    }
    var menuHoldAction: String { defaults.string(forKey: "menuHoldAction") ?? "brightness" }
    @objc func menuLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, presentedViewController == nil else { return }
        switch menuHoldAction {
        case "settings":
            let panel = Panel(browser: self)
            panel.settingsOnly = true
            panel.modalPresentationStyle = .fullScreen
            present(panel, animated: true)
        case "bookmarks": showBookmarks()
        case "history":
            let panel = Panel(browser: self)
            panel.bookmarksOnly = true
            panel.historyOnly = true
            panel.modalPresentationStyle = .fullScreen
            present(panel, animated: true)
        case "save": bookmarkCurrentPage(gesture)
        case "refresh": current.reload()
        case "home": navigate(current, home)
        case "newtab": addTab(home)
        case "none": break
        default:
            let panel = Panel(browser: self)
            panel.brightnessOnly = true
            panel.modalPresentationStyle = .overFullScreen
            panel.modalPresentationCapturesStatusBarAppearance = true
            present(panel, animated: true)
        }
    }
    var bookmarks: [Bookmark] = []
    let defaults = UserDefaults.standard
    var home: String { defaults.string(forKey: "home") ?? "https://midsubspace.com/phone" }
    var current: WKWebView { tabs[selected] }
    override var prefersStatusBarHidden: Bool { !showStatus }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }
    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = .black
        if let data = defaults.data(forKey: "bookmarks"), let saved = try? JSONDecoder().decode([Bookmark].self, from: data) { bookmarks = saved }
        let tap = UITapGestureRecognizer(target: self, action: #selector(menu))
        tap.numberOfTapsRequired = 3
        setupChrome()
        corner.backgroundColor = .clear
        corner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(corner)
        NSLayoutConstraint.activate([corner.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), corner.leadingAnchor.constraint(equalTo: view.leadingAnchor), corner.widthAnchor.constraint(equalToConstant: 48), corner.heightAnchor.constraint(equalToConstant: 48)])
        corner.addGestureRecognizer(tap)
        let urls = defaults.stringArray(forKey: "sessionURLs") ?? []
        let previous = defaults.integer(forKey: "sessionSelected")
        restoring = true
        for url in urls { addTab(url) }
        if tabs.isEmpty { addTab(home) }
        select(max(0, min(previous, tabs.count - 1)))
        restoring = false
        persistSession()
        NotificationCenter.default.addObserver(self, selector: #selector(saveOnBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
        setToolbar(toolbarVisible)
    }
    func navigate(_ web: WKWebView, _ input: String) {
        let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let address = s.contains("://") ? s : "https://" + s
        guard let url = URL(string: address), let scheme = url.scheme, ["http","https"].contains(scheme.lowercased()), url.host != nil else { return }
        if let i = tabs.firstIndex(where: { $0 === web }) {
            savedURLs[i] = url.absoluteString
            persistSession()
        }
        web.load(URLRequest(url: url))
    }
    func addTab(_ url: String? = nil) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        let web = WKWebView(frame: .zero, configuration: config)
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        web.translatesAutoresizingMaskIntoConstraints = false
        view.insertSubview(web, at: 0)
        NSLayoutConstraint.activate([web.topAnchor.constraint(equalTo: view.topAnchor), web.leadingAnchor.constraint(equalTo: view.leadingAnchor), web.trailingAnchor.constraint(equalTo: view.trailingAnchor)])
        tabs.append(web)
        savedURLs.append(url ?? home)
        observations.append(web.observe(\.url, options: [.new]) { [weak self] observed, _ in
            DispatchQueue.main.async { [weak self, weak observed] in
                guard let s = self, let w = observed else { return }
                s.recordURL(w)
                s.updateChrome()
            }
        })
        setToolbar(toolbarVisible)
        select(tabs.count - 1)
        if let url = url { navigate(web, url) }
        persistSession()
    }
    func select(_ index: Int) {
        selected = index
        for (i, web) in tabs.enumerated() { web.isHidden = i != index }
        updateChrome()
        persistSession()
    }
    func close(_ index: Int) {
        observations.remove(at: index).invalidate()
        tabs.remove(at: index).removeFromSuperview()
        savedURLs.remove(at: index)
        selected = max(0, min(selected - (index < selected ? 1 : 0), tabs.count - 1))
        setToolbar(toolbarVisible)
        if tabs.isEmpty { addTab(home) } else { select(selected) }
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url { addTab(url.absoluteString) }
        return nil
    }
    @objc func showBookmarks() {
        guard presentedViewController == nil else { return }
        let panel = Panel(browser: self)
        panel.bookmarksOnly = true
        panel.modalPresentationStyle = .fullScreen
        present(panel, animated: true)
    }
    @objc func menu() {
        guard presentedViewController == nil else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let panel = Panel(browser: self)
        panel.modalPresentationStyle = .fullScreen
        if let sheet = panel.sheetPresentationController { sheet.detents = [.large()]; sheet.prefersGrabberVisible = true }
        present(panel, animated: true)
    }
    func save() { if let data = try? JSONEncoder().encode(bookmarks) { defaults.set(data, forKey: "bookmarks") } }
}

