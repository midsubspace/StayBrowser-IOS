import UIKit
import WebKit

extension Browser {
    @objc func bookmarkCurrentPage(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        performButton(.bookmarks, hold: true)
    }
    func showBookmarkCurrentPage() {
        guard presentedViewController == nil, !tabs.isEmpty, let url = current.url else { return }
        let editor = BookmarkForm(browser: self, index: nil, name: "", url: url.absoluteString)
        present(editor, animated: true)
    }
    var navigationConfiguration: NavigationConfiguration { NavigationConfiguration.load(defaults) }
    var menuHoldAction: String { navigationConfiguration.binding(.menu).hold.rawValue }
    func setMenuHoldAction(_ action: NavigationAction) {
        var config = navigationConfiguration
        if let index = config.buttons.firstIndex(where: { $0.button == .menu }) {
            config.buttons[index].hold = action
            config.save(defaults)
        }
    }
    func resetNavigationConfiguration() {
        NavigationConfiguration.standard().save(defaults)
        rebuildToolbar()
    }
    func performButton(_ button: NavigationButton, hold: Bool = false) {
        let binding = navigationConfiguration.binding(button)
        performAction((hold ? binding.hold : binding.tap).rawValue)
    }
    @objc func menuLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, presentedViewController == nil else { return }
        performButton(.menu, hold: true)
    }
    func performAction(_ action: String) {
        guard !tabs.isEmpty, presentedViewController == nil else { return }
        guard let action = NavigationAction(rawValue: action) else { return }
        switch action {
        case .back: current.goBack()
        case .forward: current.goForward()
        case .menu: menu()
        case .tabs:
            let panel = Panel(browser: self)
            panel.tabsOnly = true
            panel.modalPresentationStyle = .fullScreen
            present(panel, animated: true)
        case .settings:
            let panel = Panel(browser: self)
            panel.settingsOnly = true
            panel.modalPresentationStyle = .fullScreen
            present(panel, animated: true)
        case .bookmarks: showBookmarks()
        case .history:
            let panel = Panel(browser: self)
            panel.bookmarksOnly = true
            panel.historyOnly = true
            panel.modalPresentationStyle = .fullScreen
            present(panel, animated: true)
        case .save: showBookmarkCurrentPage()
        case .refresh: captureReading(current);current.reload()
        case .home: navigate(current, currentIsPrivate ? searchPreferences.homepage(true) : home)
        case .newtab: if currentIsPrivate { newPrivateTab() } else { addTab(home) }
        case .privateTab: newPrivateTab()
        case .fullscreen: setToolbar(!toolbarVisible)
        case .closeTab: requestClose(selected, from: self)
        case .copyURL: UIPasteboard.general.string = current.url?.absoluteString
        case .share:
            guard let url = current.url else { return }
            let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            sheet.popoverPresentationController?.sourceView = view
            sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            present(sheet, animated: true)
        case .favorite:
            guard let url = current.url?.absoluteString else { return }
            if let index = bookmarks.firstIndex(where: { $0.url == url }) {
                bookmarks[index].favorite = !(bookmarks[index].favorite ?? false)
            } else {
                bookmarks.append(Bookmark(name: current.title ?? url, url: url, favorite: true))
            }
            save()
        case .search:
            let a = UIAlertController(title: "Search or address", message: nil, preferredStyle: .alert)
            a.addTextField { $0.placeholder = "Search or enter URL"; $0.autocapitalizationType = .none; $0.delegate = self }
            a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            a.addAction(UIAlertAction(title: "Go", style: .default) { [weak self, weak a] _ in
                guard let s = self, let input = a?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines), !input.isEmpty else { return }
                s.searchOrNavigate(input)
            })
            present(a, animated: true)
        case .volume:
            let panel = Panel(browser: self)
            panel.settingsOnly = true
            panel.settingsCategory = "Device controls"
            panel.modalPresentationStyle = .fullScreen
            present(panel, animated: true)
        case .quick:
            let panel = Panel(browser: self)
            panel.quickOnly = true
            panel.modalPresentationStyle = .fullScreen
            present(panel, animated: true)
        case .translate: translatePage(current)
        case .originalText: restoreTranslation(current)
        case .translateSelection: translatePage(current, selectionOnly: true)
        case .cancelTranslation: cancelPageTranslation()
        case .darkMode: toggleWebsiteDarkMode()
        case .darkSettings:
            let panel=Panel(browser:self);panel.settingsOnly=true;panel.settingsCategory="Website dark mode";panel.modalPresentationStyle = .fullScreen;present(panel,animated:true)
        case .saveReading: saveNamedReading()
        case .restoreReading: if let p=readingItems(current).filter({$0.url==current.url?.absoluteString}).max(by:{$0.date<$1.date}){restoreReading(p,on:current)}
        case .readingManager: showReadingSettings("Saved positions")
        case .websiteSizing: showReadingSettings("Website sizing")
        case .desktopMode: captureReading(current);changeReadingPrefs(current,site:true){$0.desktop.toggle()};applyDesktopPreference(current,host:current.url?.host);current.reload()
        case .clipboard: showClipboardLibrary(from: self)
        case .none: break
        case .brightness:
            let panel = Panel(browser: self)
            panel.brightnessOnly = true
            panel.modalPresentationStyle = .overFullScreen
            panel.modalPresentationCapturesStatusBarAppearance = true
            present(panel, animated: true)
        }
    }
}
