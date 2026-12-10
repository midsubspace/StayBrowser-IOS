import UIKit

extension Panel {
    func bookmarkDragCard(_ card: UIView, item: String) -> UIView {
        let target = BookmarkDropCard(content: card, item: item)
        target.onDrop = { [weak self] source, destination in self?.moveBookmarkItem(source, destination) }
        return target
    }
    func moveBookmarkItem(_ source: String, _ destination: String) {
        guard source != destination else { return }
        let folderTarget: String? = destination.hasPrefix("folder:") ? String(destination.dropFirst(7)) : destination.hasPrefix("destination:") ? String(destination.dropFirst(12)) : nil
        if source.hasPrefix("mark:"), let i = Int(source.dropFirst(5)), browser.bookmarks.indices.contains(i) {
            if let path = folderTarget { browser.bookmarks[i].folder = path; browser.bookmarks[i].modified = Date() }
            else if destination.hasPrefix("mark:"), let j = Int(destination.dropFirst(5)), browser.bookmarks.indices.contains(j), !sorted {
                var mark = browser.bookmarks.remove(at: i); mark.folder = browser.bookmarks.indices.contains(min(j, browser.bookmarks.count - 1)) ? browser.bookmarks[min(j, browser.bookmarks.count - 1)].folder : mark.folder
                browser.bookmarks.insert(mark, at: min(j, browser.bookmarks.count))
            } else { return }
        } else if source.hasPrefix("folder:"), let parent = folderTarget {
            let old = String(source.dropFirst(7)); guard folders.contains(old), parent != old, !parent.hasPrefix(old + "/") else { return }
            let name = old.split(separator: "/").last.map(String.init) ?? old
            let new = parent.isEmpty ? name : parent + "/" + name
            guard new != old, !folders.contains(new) else { return }
            folders = folders.map { $0 == old || $0.hasPrefix(old + "/") ? new + String($0.dropFirst(old.count)) : $0 }
            for i in browser.bookmarks.indices { let f = browser.bookmarks[i].folder ?? ""; if f == old || f.hasPrefix(old + "/") { browser.bookmarks[i].folder = new + String(f.dropFirst(old.count)) } }
        } else { return }
        browser.save(); render()
    }
}
final class BookmarkDropCard: UIView, UIDragInteractionDelegate, UIDropInteractionDelegate {
    let item: String
    var onDrop: ((String, String) -> Void)?
    init(content: UIView, item: String) {
        self.item = item; super.init(frame: .zero); content.translatesAutoresizingMaskIntoConstraints = false; addSubview(content)
        NSLayoutConstraint.activate([content.topAnchor.constraint(equalTo: topAnchor), content.bottomAnchor.constraint(equalTo: bottomAnchor), content.leadingAnchor.constraint(equalTo: leadingAnchor), content.trailingAnchor.constraint(equalTo: trailingAnchor)])
        if !item.hasPrefix("destination:") { let drag = UIDragInteraction(delegate: self); drag.isEnabled = true; addInteraction(drag) }; addInteraction(UIDropInteraction(delegate: self))
    }
    required init?(coder: NSCoder) { fatalError() }
    func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: UIDragSession) -> [UIDragItem] { let d = UIDragItem(itemProvider: NSItemProvider(object: "Bookmark" as NSString)); d.localObject = item; return [d] }
    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool { session.localDragSession != nil && session.items.first?.localObject is String }
    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal {
        var v = superview
        while let a = v { if let scroll = a as? UIScrollView { let y = session.location(in: scroll).y - scroll.contentOffset.y; let delta: CGFloat = y < 60 ? -10 : y > scroll.bounds.height - 60 ? 10 : 0; scroll.contentOffset.y = min(max(-scroll.adjustedContentInset.top, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom), max(-scroll.adjustedContentInset.top, scroll.contentOffset.y + delta)); break }; v = a.superview }
        return UIDropProposal(operation: .move)
    }
    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) { guard let source = session.items.first?.localObject as? String else { return }; DispatchQueue.main.async { [weak self] in guard let s = self else { return }; s.onDrop?(source, s.item) } }
}
