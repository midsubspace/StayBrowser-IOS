import UIKit
import WebKit

extension Browser {
    @objc func bookmarkCurrentPage(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        showBookmarkCurrentPage()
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
    var menuHoldAction: String { defaults.string(forKey: "menuHoldAction") ?? "brightness" }
    @objc func menuLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, presentedViewController == nil else { return }
        performAction(menuHoldAction)
    }
    func performAction(_ action: String) {
        guard !tabs.isEmpty, presentedViewController == nil else { return }
        switch action {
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
        case "save": showBookmarkCurrentPage()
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
}
