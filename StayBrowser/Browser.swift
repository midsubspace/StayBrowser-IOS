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
    let chrome = UIStackView()
    let addressField = UITextField()
    let tabButton = UIButton(type: .system)
    let corner = UIView()
    var pageBottoms: [NSLayoutConstraint] = []
    var observations: [NSKeyValueObservation] = []
    var toolbarVisible: Bool { defaults.object(forKey: "toolbarVisible") as? Bool ?? true }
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

