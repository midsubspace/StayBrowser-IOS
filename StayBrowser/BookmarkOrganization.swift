import UIKit

extension Panel {
    var markSort: String { browser.defaults.string(forKey: "markSort") ?? "Manual" }
    var folderMetadata: [String: String] {
        get { browser.defaults.dictionary(forKey: "folderMetadata") as? [String:String] ?? [:] }
        set { browser.defaults.set(newValue, forKey: "folderMetadata") }
    }
    func folderIcon(_ path: String) -> String { folderMetadata["icon:" + path] ?? "folder.fill" }
    func moveFolderMetadata(_ old: String, _ new: String) {
        var metadata = folderMetadata
        for (key,value) in folderMetadata {
            for prefix in ["icon:", "id:", "date:"] where key.hasPrefix(prefix) {
                let path = String(key.dropFirst(prefix.count))
                if path == old || path.hasPrefix(old + "/") { metadata.removeValue(forKey: key); metadata[prefix + new + String(path.dropFirst(old.count))] = value }
            }
        }
        folderMetadata = metadata
    }
    func orderedMarks(_ indices: [Int]) -> [Int] {
        let mode = markSort
        guard mode != "Manual" else { return indices }
        return indices.sorted { i,j in
            let a = browser.bookmarks[i], b = browser.bookmarks[j]
            switch mode {
            case "Newest","Oldest":
                if a.created != b.created { guard let x = a.created else { return false }; guard let y = b.created else { return true }; return mode == "Newest" ? x > y : x < y }
            case "Favorites": if (a.favorite ?? false) != (b.favorite ?? false) { return a.favorite == true }
            case "Domain":
                let x = URL(string: a.url)?.host ?? "", y = URL(string: b.url)?.host ?? ""
                if x != y { return x < y }
            default: break
            }
            let c = a.name.localizedCaseInsensitiveCompare(b.name)
            return c == .orderedSame ? i < j : mode == "Z–A" ? c == .orderedDescending : c == .orderedAscending
        }
    }
    var orderedFolders: [String] {
        var metadata = folderMetadata
        for path in folders where metadata["id:" + path] == nil { metadata["id:" + path] = UUID().uuidString }
        if metadata != folderMetadata { folderMetadata = metadata }
        guard markSort != "Manual" else { return folders }
        return folders.sorted { a,b in
            if markSort == "Newest" || markSort == "Oldest" {
                let x = folderMetadata["date:" + a].flatMap { Double($0) }, y = folderMetadata["date:" + b].flatMap { Double($0) }
                if x != y { guard let x = x else { return false }; guard let y = y else { return true }; return markSort == "Newest" ? x > y : x < y }
            }
            if markSort == "Count" {
                let x = browser.bookmarks.filter { ($0.folder ?? "") == a || ($0.folder ?? "").hasPrefix(a + "/") }.count
                let y = browser.bookmarks.filter { ($0.folder ?? "") == b || ($0.folder ?? "").hasPrefix(b + "/") }.count
                if x != y { return x > y }
            }
            return markSort == "Z–A" ? a.localizedCaseInsensitiveCompare(b) == .orderedDescending : a.localizedCaseInsensitiveCompare(b) == .orderedAscending
        }
    }
    func bookmarkMenu(_ i: Int) -> UIMenu {
        let m = browser.bookmarks[i]
        func act(_ title: String, _ run: @escaping (Panel) -> Void) -> UIAction { UIAction(title: title) { [weak self] _ in if let s = self { run(s) } } }
        return UIMenu(children: [
            UIMenu(title: "Open", children: [
                act("Current tab") { s in s.browser.navigate(s.browser.current, m.url); s.dismiss(animated: true) },
                act("Foreground tab") { s in s.browser.addTab(m.url, isPrivate: s.browser.currentIsPrivate); s.dismiss(animated: true) },
                act("Background tab") { s in s.browser.addTab(m.url, isPrivate: s.browser.currentIsPrivate, background: true); s.render() },
                act("Private tab") { s in s.browser.addTab(m.url, isPrivate: true); s.dismiss(animated: true) }
            ]),
            UIMenu(title: "Organize", children: [
                act("Move to folder") { s in s.present(FolderBrowser(browser: s.browser, initial: m.folder ?? "") { [weak s] path in guard let s = s, s.browser.bookmarks.indices.contains(i) else { return }; s.browser.bookmarks[i].folder = path; s.browser.save(); s.render() }, animated: true) },
                act(m.favorite == true ? "Remove favorite" : "Add favorite") { s in s.browser.bookmarks[i].favorite = !(m.favorite ?? false); s.browser.save(); s.render() },
                act("Show containing folder") { s in s.folder = m.folder ?? ""; s.query = ""; s.favoritesOnly = false; s.foldersOnly = false; s.render() },
                act("Move up") { s in s.moveMarkStep(i, -1) }, act("Move down") { s in s.moveMarkStep(i, 1) }
            ]),
            UIMenu(title: "Manage", children: [
                act("Edit bookmark") { s in s.edit(i, name: m.name, url: m.url) },
                act("Duplicate") { s in var copy = m; copy.id = UUID(); copy.created = Date(); copy.modified = Date(); s.browser.bookmarks.insert(copy, at: i+1); s.browser.save(); s.render() },
                act("Copy URL") { _ in UIPasteboard.general.string = m.url },
                act("Share") { s in let sheet = UIActivityViewController(activityItems: [m.url], applicationActivities: nil); sheet.popoverPresentationController?.sourceView = s.view; sheet.popoverPresentationController?.sourceRect = CGRect(x: s.view.bounds.midX, y: s.view.bounds.midY, width: 1, height: 1); s.present(sheet, animated: true) },
                UIAction(title: "Delete", attributes: .destructive) { [weak self] _ in self?.confirmMarkDelete(i) }
            ])
        ])
    }
    func moveMarkStep(_ i: Int, _ step: Int) {
        let siblings = browser.bookmarks.indices.filter { (browser.bookmarks[$0].folder ?? "") == (browser.bookmarks[i].folder ?? "") }
        guard let p = siblings.firstIndex(of: i), siblings.indices.contains(p+step) else { return }
        browser.bookmarks.swapAt(i, siblings[p+step]); browser.defaults.set("Manual", forKey: "markSort"); browser.save(); render()
    }
    func confirmMarkDelete(_ i: Int) {
        let a = UIAlertController(title: "Delete bookmark?", message: nil, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel)); a.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in guard let s = self, s.browser.bookmarks.indices.contains(i) else { return }; s.browser.bookmarks.remove(at: i); s.browser.save(); s.render() }); present(a, animated: true)
    }
    func folderMenu(_ path: String) -> UIMenu {
        func act(_ title: String, _ run: @escaping (Panel) -> Void) -> UIAction { UIAction(title: title) { [weak self] _ in if let s = self { run(s) } } }
        return UIMenu(children: [
            UIMenu(title: "Navigate", children: [act("Open folder") { s in s.folder = path; s.query = ""; s.render() }, act("Root") { s in s.folder = ""; s.render() }]),
            UIMenu(title: "Organize", children: [
                act("Rename") { s in s.folderEdit(path) },
                act("Move folder") { s in s.present(FolderBrowser(browser: s.browser, initial: "", excluding: path) { [weak s] target in s?.moveBookmarkItem("folder:" + path, "destination:" + target) }, animated: true) },
                UIMenu(title: "Change icon", children: ["folder.fill","star","heart","book","film","gamecontroller","globe"].map { icon in act(icon) { s in s.folderMetadata["icon:" + path] = icon; s.render() } }),
                act("Move up") { s in s.moveFolderStep(path,-1) }, act("Move down") { s in s.moveFolderStep(path,1) }
            ]),
            UIMenu(title: "Manage", children: [act("Create subfolder") { s in s.folder = path; s.folderEdit() }, act("Delete folder, keep bookmarks") { s in s.folderOptions(path) }])
        ])
    }
    func moveFolderStep(_ path: String, _ step: Int) {
        let parent = path.split(separator: "/").dropLast().joined(separator: "/")
        let siblings = folders.filter { $0.split(separator: "/").dropLast().joined(separator: "/") == parent }
        guard let p = siblings.firstIndex(of: path), siblings.indices.contains(p+step), let i = folders.firstIndex(of: path), let j = folders.firstIndex(of: siblings[p+step]) else { return }
        folders.swapAt(i,j); browser.defaults.set("Manual", forKey: "markSort"); render()
    }
}
