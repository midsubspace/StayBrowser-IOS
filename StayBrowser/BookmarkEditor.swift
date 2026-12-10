import UIKit
import WebKit

extension Panel {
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
        a.addAction(UIAlertAction(title: "Open in new tab", style: .default) { [weak self] _ in guard let s = self else { return }; s.browser.addTab(mark.url, isPrivate: s.browser.currentIsPrivate); s.dismiss(animated: true) })
        a.addAction(UIAlertAction(title: "Open in background tab", style: .default) { [weak self] _ in guard let s = self else { return }; s.browser.addTab(mark.url, isPrivate: s.browser.currentIsPrivate, background: true); s.render() })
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
}
