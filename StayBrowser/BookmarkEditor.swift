import UIKit
import WebKit

extension Panel {
    func edit(_ index: Int?, name: String, url: String) {
        let editor = BookmarkForm(browser: browser, index: index, name: name, url: url)
        editor.onSave = { [weak self] in self?.render() }
        present(editor, animated: true)
    }
    func bookmarkOptions(_ i: Int) {
        let mark = browser.bookmarks[i]
        let a = UIAlertController(title: mark.name, message: mark.url, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Open in new tab", style: .default) { [weak self] _ in guard let s = self else { return }; s.browser.addTab(mark.url, isPrivate: s.browser.currentIsPrivate); s.dismiss(animated: true) })
        a.addAction(UIAlertAction(title: "Open in background tab", style: .default) { [weak self] _ in guard let s = self else { return }; s.browser.addTab(mark.url, isPrivate: s.browser.currentIsPrivate, background: true); s.render() })
        a.addAction(UIAlertAction(title: mark.favorite == true ? "Remove favorite" : "Add favorite", style: .default) { [weak self] _ in self?.browser.bookmarks[i].favorite = !(mark.favorite ?? false); self?.browser.save(); self?.render() })
        a.addAction(UIAlertAction(title: "Move to folder", style: .default) { [weak self] _ in
            guard let s = self else { return }
            let picker = FolderBrowser(browser: s.browser, initial: mark.folder ?? "") { [weak s] f in
                guard let s = s, s.browser.bookmarks.indices.contains(i) else { return }
                s.browser.bookmarks[i].folder = f; s.browser.bookmarks[i].modified = Date(); s.browser.save(); s.render()
            }
            s.present(picker, animated: true)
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
}
