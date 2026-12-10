import UIKit
import WebKit

extension Browser {
    @objc func bookmarkCurrentPage(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        performButton(.bookmarks, hold: true)
    }
    func showBookmarkCurrentPage() {
        guard presentedViewController == nil, !tabs.isEmpty, let url = current.url else { return }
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
        case .refresh: current.reload()
        case .home: navigate(current, home)
        case .newtab: addTab(home)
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
            a.addTextField { $0.placeholder = "Search or enter URL"; $0.autocapitalizationType = .none }
            a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            a.addAction(UIAlertAction(title: "Go", style: .default) { [weak self, weak a] _ in
                guard let s = self, let input = a?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines), !input.isEmpty else { return }
                if input.contains("://") || (input.contains(".") && !input.contains(" ")) { s.navigate(s.current, input) }
                else {
                    var components = URLComponents(string: "https://www.google.com/search")
                    components?.queryItems = [URLQueryItem(name: "q", value: input)]
                    if let url = components?.url { s.navigate(s.current, url.absoluteString) }
                }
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
