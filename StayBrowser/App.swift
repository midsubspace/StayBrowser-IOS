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
    struct Bookmark: Codable { var name: String; var url: String }
    var tabs: [WKWebView] = []
    var selected = 0
    var bookmarks: [Bookmark] = []
    let defaults = UserDefaults.standard
    var home: String { defaults.string(forKey: "home") ?? "https://midsubspace.com/phone" }
    var current: WKWebView { tabs[selected] }
    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }
    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = .black
        if let data = defaults.data(forKey: "bookmarks"), let saved = try? JSONDecoder().decode([Bookmark].self, from: data) { bookmarks = saved }
        let tap = UITapGestureRecognizer(target: self, action: #selector(menu))
        tap.numberOfTapsRequired = 3
        let corner = UIView()
        corner.backgroundColor = .clear
        corner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(corner)
        NSLayoutConstraint.activate([corner.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), corner.leadingAnchor.constraint(equalTo: view.leadingAnchor), corner.widthAnchor.constraint(equalToConstant: 48), corner.heightAnchor.constraint(equalToConstant: 48)])
        corner.addGestureRecognizer(tap)
        addTab(home)
    }
    func navigate(_ web: WKWebView, _ input: String) {
        let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let address = s.contains("://") ? s : "https://" + s
        guard let url = URL(string: address), let scheme = url.scheme, ["http","https"].contains(scheme.lowercased()), url.host != nil else { return }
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
        NSLayoutConstraint.activate([web.topAnchor.constraint(equalTo: view.topAnchor), web.bottomAnchor.constraint(equalTo: view.bottomAnchor), web.leadingAnchor.constraint(equalTo: view.leadingAnchor), web.trailingAnchor.constraint(equalTo: view.trailingAnchor)])
        tabs.append(web)
        select(tabs.count - 1)
        if let url = url { navigate(web, url) }
    }
    func select(_ index: Int) {
        selected = index
        for (i, web) in tabs.enumerated() { web.isHidden = i != index }
    }
    func close(_ index: Int) {
        tabs.remove(at: index).removeFromSuperview()
        if tabs.isEmpty { addTab(home) } else { select(max(0, min(selected - (index < selected ? 1 : 0), tabs.count - 1))) }
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url { addTab(url.absoluteString) }
        return nil
    }
    @objc func menu() {
        guard presentedViewController == nil else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let panel = Panel(browser: self)
        panel.modalPresentationStyle = .pageSheet
        if let sheet = panel.sheetPresentationController { sheet.detents = [.large()]; sheet.prefersGrabberVisible = true }
        present(panel, animated: true)
    }
    func save() { if let data = try? JSONEncoder().encode(bookmarks) { defaults.set(data, forKey: "bookmarks") } }
}

final class Panel: UIViewController {
    unowned let browser: Browser
    let stack = UIStackView()
    init(browser: Browser) { self.browser = browser; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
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
        c.baseBackgroundColor = UIColor(white: 0.14, alpha: 1)
        c.baseForegroundColor = .white
        c.cornerStyle = .large
        c.contentInsets = NSDirectionalEdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14)
        let b = UIButton(configuration: c, primaryAction: UIAction { _ in action() })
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
        heading("Bookmarks")
        stack.addArrangedSubview(button("Bookmark current page", "star") { [weak self] in guard let s = self, let url = s.browser.current.url else { return }; s.edit(nil, name: s.browser.current.title ?? url.host ?? "Bookmark", url: url.absoluteString) })
        stack.addArrangedSubview(button("Add bookmark", "plus") { [weak self] in self?.edit(nil, name: "", url: "") })
        for (i, mark) in browser.bookmarks.enumerated() {
            let r = UIStackView()
            r.spacing = 8
            r.addArrangedSubview(button(mark.name, "bookmark") { [weak self] in guard let s = self else { return }; s.browser.navigate(s.browser.current, mark.url); s.dismiss(animated: true) })
            let more = button("", "ellipsis") { [weak self] in self?.bookmarkOptions(i) }
            more.widthAnchor.constraint(equalToConstant: 55).isActive = true
            r.addArrangedSubview(more)
            stack.addArrangedSubview(r)
        }
        heading("Settings")
        stack.addArrangedSubview(button("Change homepage", "house") { [weak self] in self?.changeHome() })
        let note = UILabel()
        note.text = "Automatic refresh: Off\nTabs stay in memory while iOS permits.\nTriple-tap the top-left corner to open controls."
        note.numberOfLines = 0
        note.textColor = .secondaryLabel
        note.font = .systemFont(ofSize: 14)
        stack.addArrangedSubview(note)
    }
    func edit(_ index: Int?, name: String, url: String) {
        let a = UIAlertController(title: "Bookmark", message: nil, preferredStyle: .alert)
        a.addTextField { $0.text = name; $0.placeholder = "Name" }
        a.addTextField { $0.text = url; $0.placeholder = "URL"; $0.keyboardType = .URL }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.addAction(UIAlertAction(title: "Save", style: .default) { [weak self, weak a] _ in
            guard let s = self, let fields = a?.textFields, let n = fields[0].text, let u = fields[1].text, !n.isEmpty, !u.isEmpty else { return }
            let mark = Browser.Bookmark(name: n, url: u)
            if let i = index { s.browser.bookmarks[i] = mark } else { s.browser.bookmarks.append(mark) }
            s.browser.save(); s.render()
        })
        present(a, animated: true)
    }
    func bookmarkOptions(_ i: Int) {
        let mark = browser.bookmarks[i]
        let a = UIAlertController(title: mark.name, message: mark.url, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Open in new tab", style: .default) { [weak self] _ in self?.browser.addTab(mark.url); self?.dismiss(animated: true) })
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
