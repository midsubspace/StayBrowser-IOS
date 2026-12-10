import UIKit
import WebKit

extension Panel {
    func folderEdit(_ old: String? = nil) {
        let a = UIAlertController(title: old == nil ? "New folder" : "Rename folder", message: nil, preferredStyle: .alert)
        a.addTextField { $0.text = old?.components(separatedBy: "/").last }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.addAction(UIAlertAction(title: "Save", style: .default) { [weak self, weak a] _ in
            guard let s = self, let n = a?.textFields?.first?.text, !n.isEmpty, !n.contains("/") else { return }
            let parent = old.map { $0.components(separatedBy: "/").dropLast().joined(separator: "/") } ?? s.folder
            let p = parent.isEmpty ? n : parent + "/" + n
            guard !s.folders.contains(p) else { return }
            if let old = old {
                s.moveFolderMetadata(old, p)
                s.folders = s.folders.map { $0 == old || $0.hasPrefix(old + "/") ? p + String($0.dropFirst(old.count)) : $0 }
                for i in s.browser.bookmarks.indices { let f = s.browser.bookmarks[i].folder ?? ""; if f == old || f.hasPrefix(old + "/") { s.browser.bookmarks[i].folder = p + String(f.dropFirst(old.count)) } }
            } else { s.folders.append(p); s.folderMetadata["id:" + p] = UUID().uuidString; s.folderMetadata["date:" + p] = String(Date().timeIntervalSince1970) }
            s.browser.save(); s.render()
        })
        present(a, animated: true)
    }
    func folderOptions(_ path: String) {
        let a = UIAlertController(title: path, message: nil, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Rename", style: .default) { [weak self] _ in self?.folderEdit(path) })
        a.addAction(UIAlertAction(title: "Delete folder, keep bookmarks", style: .destructive) { [weak self] _ in
            guard let s = self else { return }
            var metadata = s.folderMetadata
            for key in metadata.keys.filter({ key in ["id:","date:","icon:"].contains { prefix in key == prefix + path || key.hasPrefix(prefix + path + "/") } }) { metadata.removeValue(forKey: key) }
            s.folderMetadata = metadata
            s.folders.removeAll { $0 == path || $0.hasPrefix(path + "/") }
            for i in s.browser.bookmarks.indices { let f = s.browser.bookmarks[i].folder ?? ""; if f == path || f.hasPrefix(path + "/") { s.browser.bookmarks[i].folder = nil } }
            s.browser.save(); s.render()
        })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel)); present(a, animated: true)
    }
}
