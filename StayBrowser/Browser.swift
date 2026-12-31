import UIKit
import WebKit

final class Browser: UIViewController, WKUIDelegate, WKNavigationDelegate, UIGestureRecognizerDelegate {
    struct Bookmark: Codable { var name: String; var url: String; var folder: String? = nil; var favorite: Bool? = nil; var icon: String? = nil; var id: UUID? = nil; var created: Date? = nil; var modified: Date? = nil }
    var translationHost: UIViewController?
    var translationToken: String?
    var translationPrefetchWeb: WKWebView?
    var translationPrefetchDelegate: TranslationPrefetchDelegate?
    var tabs: [WKWebView] = []
    var privateAppearance: [ObjectIdentifier: WebsiteDarkSettings] = [:]
    var lastWebsiteSystemStyle: UIUserInterfaceStyle = .unspecified
    var privateReadingPrefs: [ObjectIdentifier:ReadingPreferences] = [:]
    var privateReadingPositions: [ObjectIdentifier:ReadingStore] = [:]
    var pendingReading: [ObjectIdentifier:ReadingPosition] = [:]
    var readingExplicit = Set<ObjectIdentifier>()
    var readingRestoring = Set<ObjectIdentifier>()
    var readingTimer: Timer?
    var lastReadingSave = Date.distantPast
    var selected = 0
    var savedURLs: [String] = []
    var tabRecords: [BrowserTabRecord] = []
    var privateTabIDs: Set<UUID> = []
    var privateDataStore: WKWebsiteDataStore? = nil
    lazy var storage = BrowserStorage(defaults: defaults)
    lazy var websitePreferences = storage.loadWebsitePreferences()
    var pendingScroll: [ObjectIdentifier: CGPoint] = [:]
    var restoring = false
    var showStatus: Bool { defaults.bool(forKey: "showStatus") }
    var historyMode: String { defaults.string(forKey: "historyMode") ?? "manual" }
    var historyDays: Int { max(1, defaults.object(forKey: "historyDays") as? Int ?? 30) }
    let chrome = UIStackView()
    let addressField = UITextField()
    let clipboardPrototype = ClipboardMenuPrototype()
    let tabButton = UIButton(type: .system)
    let corner = UIView()
    var customGestures: [UIGestureRecognizer] = []
    var gestureKinds: [ObjectIdentifier: BrowserGesture] = [:]
    let floatingButton = UIButton(type: .system)
    var pendingToolbarHide: DispatchWorkItem?
    var scrollDirection = 0
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let style = websiteSystemStyle
        if style != lastWebsiteSystemStyle { lastWebsiteSystemStyle = style; refreshWebsiteDarkMode() }
        updateFloatingNavigation()
    }
    var chromePosition: NSLayoutConstraint?
    var pageTops: [NSLayoutConstraint] = []
    var toolbarAppearance: ToolbarAppearance { ToolbarAppearance.load(defaults) }
    var pageBottoms: [NSLayoutConstraint] = []
    var titleObservations: [NSKeyValueObservation] = []
    var observations: [NSKeyValueObservation] = []
    var toolbarVisible: Bool { defaults.object(forKey: "toolbarVisible") as? Bool ?? true }
    var bookmarks: [Bookmark] = []
    let defaults = UserDefaults.standard
    var home: String { let value = defaults.string(forKey: "home") ?? ""; return BrowserStorage.validURL(value) ? value : "https://midsubspace.com/phone" }
    var current: WKWebView { tabs[selected] }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { orientationMask }
    override var prefersStatusBarHidden: Bool { !showStatus }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }
    override func viewDidLoad() {
        super.viewDidLoad()
        NotificationCenter.default.addObserver(self, selector: #selector(refreshWebsiteAppearanceOnActivation), name: UIApplication.didBecomeActiveNotification, object: nil)
        applyDevicePreferences()
        NotificationCenter.default.addObserver(self, selector: #selector(deviceBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(deviceForeground), name: UIApplication.willEnterForegroundNotification, object: nil)
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = .black
        bookmarks = storage.loadBookmarks(Bookmark.self)
        var seen = Set<UUID>()
        for i in bookmarks.indices { if let id = bookmarks[i].id, seen.insert(id).inserted { continue }; let id = UUID(); bookmarks[i].id = id; seen.insert(id) }
        save()
        let tap = UITapGestureRecognizer(target: self, action: #selector(revealNavigation))
        tap.numberOfTapsRequired = 3
        navigationConfiguration.save(defaults)
        setupChrome()
        NotificationCenter.default.addObserver(self, selector: #selector(resetClipboardPrototype), name: UIApplication.didEnterBackgroundNotification, object: nil)
        corner.backgroundColor = .clear
        corner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(corner)
        NSLayoutConstraint.activate([corner.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), corner.leadingAnchor.constraint(equalTo: view.leadingAnchor), corner.widthAnchor.constraint(equalToConstant: 48), corner.heightAnchor.constraint(equalToConstant: 48)])
        corner.addGestureRecognizer(tap)
        setupFloatingNavigation()
        installCustomGestures()
        let session = startupSession()
        let previous = session.tabs.firstIndex { $0.id == session.selectedID } ?? 0
        restoring = true
        for record in session.tabs { addTab(record.url, record: record) }
        if tabs.isEmpty { addTab(home) }
        select(max(0, min(previous, tabs.count - 1)))
        restoring = false
        persistSession()
        NotificationCenter.default.addObserver(self, selector: #selector(saveOnBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
        setToolbar(toolbarVisible)
        startReadingTimer()
    }
    @objc func showBookmarks() {
        guard presentedViewController == nil else { return }
        let panel = Panel(browser: self)
        panel.bookmarksOnly = true
        panel.modalPresentationStyle = .fullScreen
        present(panel, animated: true)
    }
    @objc func revealNavigation() { performAction("menu") }
    @objc func menu() {
        guard presentedViewController == nil else { return }
        if toolbarAppearance.haptics { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        let panel = Panel(browser: self)
        panel.modalPresentationStyle = .fullScreen
        if let sheet = panel.sheetPresentationController { sheet.detents = [.large()]; sheet.prefersGrabberVisible = true }
        present(panel, animated: true)
    }
    func save() { for i in bookmarks.indices where bookmarks[i].id == nil { bookmarks[i].id = UUID(); bookmarks[i].created = Date() }; storage.saveBookmarks(bookmarks) }
}

