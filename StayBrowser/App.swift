import UIKit
import WebKit

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.rootViewController = Browser()
        w.makeKeyAndVisible()
        window = w
        return true
    }
}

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

final class Panel: UIViewController {
    unowned let browser: Browser
    let stack = UIStackView()
    var bookmarksOnly = false
    var settingsOnly = false
    var brightnessOnly = false
    var folder = ""
    var query = ""
    var favoritesOnly = false
    var historyOnly = false
    var foldersOnly = false
    var sorted = false
    var folders: [String] {
        get { browser.defaults.stringArray(forKey: "folders") ?? [] }
        set { browser.defaults.set(newValue, forKey: "folders") }
    }
    func folderEdit(_ old: String? = nil) {
        let a = UIAlertController(title: old == nil ? "New folder" : "Rename folder", message: nil, preferredStyle: .alert)
        a.addTextField { $0.text = old?.components(separatedBy: "/").last }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.addAction(UIAlertAction(title: "Save", style: .default) { [weak self, weak a] _ in
            guard let s = self, let n = a?.textFields?.first?.text, !n.isEmpty, !n.contains("/") else { return }
            let parent = old.map { $0.components(separatedBy: "/").dropLast().joined(separator: "/") } ?? s.folder
            let p = parent.isEmpty ? n : parent + "/" + n
            guard !s.folders.contains(p) else { return }
            if let old = old {
                s.folders = s.folders.map { $0 == old || $0.hasPrefix(old + "/") ? p + String($0.dropFirst(old.count)) : $0 }
                for i in s.browser.bookmarks.indices { let f = s.browser.bookmarks[i].folder ?? ""; if f == old || f.hasPrefix(old + "/") { s.browser.bookmarks[i].folder = p + String(f.dropFirst(old.count)) } }
            } else { s.folders.append(p) }
            s.browser.save(); s.render()
        })
        present(a, animated: true)
    }
    func folderOptions(_ path: String) {
        let a = UIAlertController(title: path, message: nil, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Rename", style: .default) { [weak self] _ in self?.folderEdit(path) })
        a.addAction(UIAlertAction(title: "Delete folder, keep bookmarks", style: .destructive) { [weak self] _ in
            guard let s = self else { return }
            s.folders.removeAll { $0 == path || $0.hasPrefix(path + "/") }
            for i in s.browser.bookmarks.indices { let f = s.browser.bookmarks[i].folder ?? ""; if f == path || f.hasPrefix(path + "/") { s.browser.bookmarks[i].folder = nil } }
            s.browser.save(); s.render()
        })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel)); present(a, animated: true)
    }
    override var prefersStatusBarHidden: Bool { !browser.showStatus }
    init(browser: Browser) { self.browser = browser; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = brightnessOnly ? UIColor.black.withAlphaComponent(0.88) : .black
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16), scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor), scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor), stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor), stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -20), stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 20), stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -20), stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40)])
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
        for v in stack.arrangedSubviews { stack.removeArrangedSubview(v); v.removeFromSuperview() }
        if brightnessOnly {
            heading("Screen brightness")
            let label = UILabel()
            label.textColor = .white
            label.text = "\(Int((UIScreen.main.brightness * 100).rounded()))%"
            stack.addArrangedSubview(label)
            let slider = UISlider()
            slider.minimumValue = 0
            slider.maximumValue = 1
            slider.value = Float(UIScreen.main.brightness)
            slider.minimumTrackTintColor = .systemBlue
            slider.accessibilityLabel = "Screen brightness"
            slider.addAction(UIAction { [weak slider, weak label] _ in
                guard let value = slider?.value else { return }
                UIScreen.main.brightness = CGFloat(value)
                label?.text = "\(Int((value * 100).rounded()))%"
            }, for: .valueChanged)
            stack.addArrangedSubview(slider)
            stack.addArrangedSubview(button("Done", "xmark") { [weak self] in self?.dismiss(animated: true) })
            return
        }
        if settingsOnly {
            heading("Settings")
            stack.addArrangedSubview(button("Back to menu", "chevron.left") { [weak self] in self?.settingsOnly = false; self?.render() })
            stack.addArrangedSubview(button(browser.showStatus ? "Status bar: On" : "Status bar: Off", "iphone") { [weak self] in
                guard let s = self else { return }
                s.browser.defaults.set(!s.browser.showStatus, forKey: "showStatus")
                s.setNeedsStatusBarAppearanceUpdate(); s.browser.setNeedsStatusBarAppearanceUpdate(); s.render()
            })
            stack.addArrangedSubview(button(browser.toolbarVisible ? "Browser toolbar: On" : "Browser toolbar: Off", "rectangle.bottomthird.inset.filled") { [weak self] in guard let s = self else { return }; s.browser.setToolbar(!s.browser.toolbarVisible); s.render() })
            stack.addArrangedSubview(button("Change homepage", "house") { [weak self] in self?.changeHome() })
            let actions = [("brightness", "Screen brightness"), ("settings", "Settings"), ("bookmarks", "Bookmarks"), ("history", "Browsing history"), ("save", "Bookmark current page"), ("refresh", "Refresh page"), ("home", "Homepage"), ("newtab", "New tab"), ("none", "Disabled")]
            let selectedAction = actions.first { $0.0 == browser.menuHoldAction }?.1 ?? "Screen brightness"
            stack.addArrangedSubview(button("Menu long press: " + selectedAction, "hand.tap") { [weak self] in
                guard let s = self else { return }
                let a = UIAlertController(title: "Menu long press", message: "Choose what holding the three-dot button does.", preferredStyle: .alert)
                for (key, title) in actions {
                    a.addAction(UIAlertAction(title: title, style: .default) { _ in s.browser.defaults.set(key, forKey: "menuHoldAction"); s.render() })
                }
                a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
                s.present(a, animated: true)
            })
            heading("Screen brightness")
            let brightnessLabel = UILabel()
            brightnessLabel.textColor = .white
            brightnessLabel.font = .monospacedDigitSystemFont(ofSize: 16, weight: .medium)
            brightnessLabel.text = "\(Int((UIScreen.main.brightness * 100).rounded()))%"
            stack.addArrangedSubview(brightnessLabel)
            let brightness = UISlider()
            brightness.minimumValue = 0
            brightness.maximumValue = 1
            brightness.value = Float(UIScreen.main.brightness)
            brightness.minimumTrackTintColor = .systemBlue
            brightness.accessibilityLabel = "Screen brightness"
            brightness.addAction(UIAction { [weak brightness, weak brightnessLabel] _ in
                guard let value = brightness?.value else { return }
                UIScreen.main.brightness = CGFloat(value)
                brightnessLabel?.text = "\(Int((value * 100).rounded()))%"
            }, for: .valueChanged)
            stack.addArrangedSubview(brightness)
            heading("History retention")
            for (mode, label) in [("manual", "Manual deletion only"), ("never", "Never delete"), ("auto", "Automatic deletion")] {
                stack.addArrangedSubview(button(label, browser.historyMode == mode ? "checkmark.circle.fill" : "circle") { [weak self] in guard let s = self else { return }; s.browser.defaults.set(mode, forKey: "historyMode"); s.browser.pruneHistory(); s.render() })
            }
            if browser.historyMode == "auto" {
                for days in [1, 7, 30, 90, 365] {
                    stack.addArrangedSubview(button("After \(days) days", browser.historyDays == days ? "checkmark.circle.fill" : "circle") { [weak self] in guard let s = self else { return }; s.browser.defaults.set(days, forKey: "historyDays"); s.browser.pruneHistory(); s.render() })
                }
            }
            return
        }
        if !bookmarksOnly {
        heading("Stay Browser")
        stack.addArrangedSubview(button("Done", "xmark") { [weak self] in self?.dismiss(animated: true) })
        let field = UITextField()
        field.text = browser.current.url?.absoluteString ?? ""
        field.placeholder = "Website address"
        field.textColor = .white
        field.backgroundColor = UIColor(white: 0.12, alpha: 1)
        field.borderStyle = .roundedRect
        field.keyboardType = .URL
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.heightAnchor.constraint(equalToConstant: 50).isActive = true
        stack.addArrangedSubview(field)
        stack.addArrangedSubview(button("Go", "arrow.right") { [weak self, weak field] in guard let s = self else { return }; s.browser.navigate(s.browser.current, field?.text ?? ""); s.dismiss(animated: true) })
        row([button("Back", "chevron.left") { [weak self] in self?.browser.current.goBack(); self?.dismiss(animated: true) }, button("Forward", "chevron.right") { [weak self] in self?.browser.current.goForward(); self?.dismiss(animated: true) }])
        row([button("Home", "house") { [weak self] in guard let s = self else { return }; s.browser.navigate(s.browser.current, s.browser.home); s.dismiss(animated: true) }, button("Refresh", "arrow.clockwise") { [weak self] in self?.browser.current.reload(); self?.dismiss(animated: true) }])
        heading("Tabs · \(browser.tabs.count)")
        stack.addArrangedSubview(button("New tab", "plus") { [weak self] in guard let s = self else { return }; s.browser.addTab(s.browser.home); s.render() })
        for (i, web) in browser.tabs.enumerated() {
            let r = UIStackView()
            r.spacing = 8
            r.addArrangedSubview(button(web.title ?? web.url?.host ?? "New tab", i == browser.selected ? "checkmark.circle.fill" : "square") { [weak self] in self?.browser.select(i); self?.dismiss(animated: true) })
            let close = button("", "xmark") { [weak self] in self?.browser.close(i); self?.render() }
            close.widthAnchor.constraint(equalToConstant: 55).isActive = true
            r.addArrangedSubview(close)
            stack.addArrangedSubview(r)
        }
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
    func edit(_ index: Int?, name: String, url: String) {
        let a = UIAlertController(title: "Bookmark", message: nil, preferredStyle: .alert)
        a.addTextField { $0.text = name; $0.placeholder = "Name" }
        a.addTextField { $0.text = url; $0.placeholder = "URL"; $0.keyboardType = .URL }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.addAction(UIAlertAction(title: "Save", style: .default) { [weak self, weak a] _ in
            guard let s = self, let fields = a?.textFields, let n = fields[0].text, let u = fields[1].text, !n.isEmpty, !u.isEmpty else { return }
            let mark = Browser.Bookmark(name: n, url: u)
            if let i = index { s.browser.bookmarks[i].name = n; s.browser.bookmarks[i].url = u } else {
                let p = UIAlertController(title: "Save bookmark to folder", message: "Root is the default destination.", preferredStyle: .alert)
                for folder in [""] + s.folders {
                    p.addAction(UIAlertAction(title: folder.isEmpty ? "Root (default)" : folder, style: .default) { _ in
                        var item = mark; item.folder = folder; s.browser.bookmarks.append(item); s.browser.save(); s.render()
                    })
                }
                p.addAction(UIAlertAction(title: "Cancel", style: .cancel))
                s.present(p, animated: true)
                return
            }
            s.browser.save(); s.render()
        })
        present(a, animated: true)
    }
    func bookmarkOptions(_ i: Int) {
        let mark = browser.bookmarks[i]
        let a = UIAlertController(title: mark.name, message: mark.url, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Open in new tab", style: .default) { [weak self] _ in self?.browser.addTab(mark.url); self?.dismiss(animated: true) })
        a.addAction(UIAlertAction(title: mark.favorite == true ? "Remove favorite" : "Add favorite", style: .default) { [weak self] _ in self?.browser.bookmarks[i].favorite = !(mark.favorite ?? false); self?.browser.save(); self?.render() })
        a.addAction(UIAlertAction(title: "Move to folder", style: .default) { [weak self] _ in
            guard let s = self else { return }
            let p = UIAlertController(title: "Choose folder", message: nil, preferredStyle: .alert)
            for f in [""] + s.folders { p.addAction(UIAlertAction(title: f.isEmpty ? "Root" : f, style: .default) { _ in s.browser.bookmarks[i].folder = f; s.browser.save(); s.render() }) }
            p.addAction(UIAlertAction(title: "Cancel", style: .cancel)); s.present(p, animated: true)
        })
        a.addAction(UIAlertAction(title: "Change icon", style: .default) { [weak self] _ in
            guard let s = self else { return }
            let p = UIAlertController(title: "Icon", message: nil, preferredStyle: .alert)
            for icon in ["bookmark", "globe", "infinity", "heart", "book", "gamecontroller", "film", "star"] { p.addAction(UIAlertAction(title: icon, style: .default) { _ in s.browser.bookmarks[i].icon = icon; s.browser.save(); s.render() }) }
            p.addAction(UIAlertAction(title: "Cancel", style: .cancel)); s.present(p, animated: true)
        })
        a.addAction(UIAlertAction(title: "Edit", style: .default) { [weak self] _ in self?.edit(i, name: mark.name, url: mark.url) })
        a.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in self?.browser.bookmarks.remove(at: i); self?.browser.save(); self?.render() })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(a, animated: true)
    }
    func changeHome() {
        let a = UIAlertController(title: "Homepage", message: nil, preferredStyle: .alert)
        a.addTextField { $0.text = self.browser.home; $0.keyboardType = .URL }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.addAction(UIAlertAction(title: "Save", style: .default) { [weak self, weak a] _ in if let u = a?.textFields?.first?.text, !u.isEmpty { self?.browser.defaults.set(u, forKey: "home") } })
        present(a, animated: true)
    }
}
