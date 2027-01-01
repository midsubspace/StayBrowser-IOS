import UIKit
import WebKit

final class Panel: UIViewController {
    unowned let browser: Browser
    let stack = UIStackView()
    let tabHeader = UIStackView()
    let tabFooter = UIStackView()
    var tabsOnly = false
    var liveSearchRefresh = false
    var tabQuery = ""
    var tabReordering = false
    var privateTabsOnly: Bool? = nil
    var tabGroupFilter: UUID? = nil
    var ungroupedTabsOnly = false
    var bookmarksOnly = false
    var readingSiteScope = false
    var readingQuery = ""
    var darkSiteScope = false
    var fontSiteScope = false
    var settingsQuery = ""
    var settingFocus: String?
    var settingScroll: UIScrollView?
    var tabDropTargets: UIStackView?
    var tabDragActive = false
    var backupExportURL: URL?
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
    var markReordering = false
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
        let scroll = UIScrollView(); settingScroll = scroll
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
        NSLayoutConstraint.activate([shell.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8), shell.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor), shell.leadingAnchor.constraint(equalTo: view.leadingAnchor), shell.trailingAnchor.constraint(equalTo: view.trailingAnchor), stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor), stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -20), stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 20), stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -20), stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40)])
        scroll.keyboardDismissMode = .interactive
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
        b.titleLabel?.numberOfLines = 0
        b.accessibilityLabel = title
        b.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return b
    }
    func heading(_ title: String) {
        let l = UILabel()
        l.text = title
        l.numberOfLines = 0; l.accessibilityTraits = .header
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
        if !liveSearchRefresh { for bar in [tabHeader, tabFooter] {
            for child in bar.arrangedSubviews { bar.removeArrangedSubview(child); child.removeFromSuperview() }
            bar.isHidden = !(tabsOnly || bookmarksOnly || closedOnly || (settingsOnly && settingsCategory == nil))
        } }
        stack.spacing = bookmarksOnly && !historyOnly ? CGFloat(tabNumber("markSpacing", 8, 4, 20)) : 12
        if closedOnly { renderClosedTabs(); return }
        if tabsOnly { renderTabs(); return }
        if bookmarksOnly && historyOnly { renderHistoryManager(); return }
        if bookmarksOnly && !historyOnly { renderBookmarkManager(); return }
        if quickOnly { renderQuick(); return }
        if brightnessOnly { renderBrightness(); return }
        if settingsOnly { renderSettings(); view.setNeedsLayout(); view.layoutIfNeeded(); if !liveSearchRefresh { settingScroll?.setContentOffset(.zero, animated: false) }; focusSettingIfNeeded(); return }
        renderMainMenu()
        view.setNeedsLayout(); view.layoutIfNeeded()
        if !liveSearchRefresh { settingScroll?.setContentOffset(.zero, animated: false) }
    }
    func refreshSearchResults() {
        liveSearchRefresh = true
        defer { liveSearchRefresh = false }
        render()
    }
    func changeHome() {
        let a = UIAlertController(title: "Homepage", message: nil, preferredStyle: .alert)
        a.addTextField { $0.text = self.browser.home; $0.keyboardType = .URL }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.addAction(UIAlertAction(title: "Save", style: .default) { [weak self, weak a] _ in if let u = a?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines), !u.isEmpty { let address = u.contains("://") ? u : "https://" + u; if BrowserStorage.validURL(address) { self?.browser.defaults.set(address, forKey: "home") } } })
        present(a, animated: true)
    }
}
