import UIKit

extension Panel {
    func bookmarkDragCard(_ card: UIView, item: String) -> UIView {
        let target = BookmarkDropCard(content: card, item: item)
        target.haptics = browser.defaults.bool(forKey: "markDragHaptics")
        target.onDrop = { [weak self] source, destination in self?.moveBookmarkItem(source, destination) }
        return target
    }
    func moveBookmarkItem(_ source: String, _ destination: String) {
        guard source != destination else { return }
        let folderTarget: String? = destination.hasPrefix("folder:") ? String(destination.dropFirst(7)) : destination.hasPrefix("destination:") ? String(destination.dropFirst(12)) : nil
        if source.hasPrefix("mark:"), let i = Int(source.dropFirst(5)), browser.bookmarks.indices.contains(i) {
            if let path = folderTarget { guard path.isEmpty || folders.contains(path) else { return }; browser.bookmarks[i].folder = path; browser.bookmarks[i].modified = Date() }
            else if destination.hasPrefix("mark:"), let j = Int(destination.dropFirst(5)), browser.bookmarks.indices.contains(j), markSort == "Manual" {
                let targetFolder = browser.bookmarks[j].folder
                var mark = browser.bookmarks.remove(at: i); mark.folder = targetFolder
                browser.bookmarks.insert(mark, at: min(j, browser.bookmarks.count))
            } else { return }
        } else if source.hasPrefix("folder:"), let parent = folderTarget {
            let old = String(source.dropFirst(7)); guard folders.contains(old), parent != old, !parent.hasPrefix(old + "/") else { return }
            if markReordering && destination.hasPrefix("folder:") {
                guard markSort == "Manual", old.split(separator: "/").dropLast() == parent.split(separator: "/").dropLast(), let i = folders.firstIndex(of: old), let j = folders.firstIndex(of: parent) else { return }
                var order = folders; let value = order.remove(at: i); order.insert(value, at: min(j, order.count)); folders = order; render(); return
            }
            let name = old.split(separator: "/").last.map(String.init) ?? old
            let new = parent.isEmpty ? name : parent + "/" + name
            guard new != old, !folders.contains(new) else { return }
            moveFolderMetadata(old, new)
            folders = folders.map { $0 == old || $0.hasPrefix(old + "/") ? new + String($0.dropFirst(old.count)) : $0 }
            for i in browser.bookmarks.indices { let f = browser.bookmarks[i].folder ?? ""; if f == old || f.hasPrefix(old + "/") { browser.bookmarks[i].folder = new + String(f.dropFirst(old.count)) } }
        } else { return }
        browser.save(); render()
    }
}
final class BookmarkDropCard: UIView, UIDragInteractionDelegate, UIDropInteractionDelegate {
    private var edgeTimer: Timer?
    private weak var edgeScroll: UIScrollView?
    private var edgeDelta: CGFloat = 0
    deinit { edgeTimer?.invalidate() }
    let item: String
    var haptics = false
    var onDrop: ((String, String) -> Void)?
    init(content: UIView, item: String) {
        self.item = item; super.init(frame: .zero); content.translatesAutoresizingMaskIntoConstraints = false; addSubview(content)
        NSLayoutConstraint.activate([content.topAnchor.constraint(equalTo: topAnchor), content.bottomAnchor.constraint(equalTo: bottomAnchor), content.leadingAnchor.constraint(equalTo: leadingAnchor), content.trailingAnchor.constraint(equalTo: trailingAnchor)])
        if !item.hasPrefix("destination:") { let drag = UIDragInteraction(delegate: self); drag.isEnabled = true; addInteraction(drag) }; addInteraction(UIDropInteraction(delegate: self))
    }
    required init?(coder: NSCoder) { fatalError() }
    func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: UIDragSession) -> [UIDragItem] { let d = UIDragItem(itemProvider: NSItemProvider(object: "Bookmark" as NSString)); d.localObject = item; return [d] }
    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool { session.localDragSession != nil && (session.items.first?.localObject as? String).map { $0 != item } == true }
    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal {
        var v = superview
        while let a = v { if let scroll = a as? UIScrollView { let y = session.location(in: scroll).y - scroll.contentOffset.y; let edge: CGFloat = 75; let delta: CGFloat = y < edge ? -min(24, max(0, (edge-y)/edge*24)) : y > scroll.bounds.height-edge ? min(24, max(0, (y-scroll.bounds.height+edge)/edge*24)) : 0; edgeScroll = scroll; edgeDelta = delta; if delta == 0 { edgeTimer?.invalidate(); edgeTimer = nil }; if delta != 0 && edgeTimer == nil { edgeTimer = Timer(timeInterval: 0.04, repeats: true) { [weak self] _ in guard let s = self, let scroll = s.edgeScroll else { return }; let low = -scroll.adjustedContentInset.top; let high = max(low, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom); scroll.contentOffset.y = min(high, max(low, scroll.contentOffset.y + s.edgeDelta)) }; if let timer = edgeTimer { RunLoop.main.add(timer, forMode: .common) } }; break }; v = a.superview }
        return UIDropProposal(operation: .move)
    }
    func dropInteraction(_ interaction: UIDropInteraction, sessionDidEnter session: UIDropSession) { layer.borderWidth = 2; layer.borderColor = UIColor.systemBlue.cgColor; if haptics { UIImpactFeedbackGenerator(style: .light).impactOccurred() } }
    func dropInteraction(_ interaction: UIDropInteraction, sessionDidExit session: UIDropSession) { stopEdge() }
    func dropInteraction(_ interaction: UIDropInteraction, sessionDidEnd session: UIDropSession) { stopEdge() }
    func stopEdge() { edgeTimer?.invalidate(); edgeTimer = nil; edgeScroll = nil; edgeDelta = 0; layer.borderWidth = 0 }
    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) { guard let source = session.items.first?.localObject as? String else { return }; DispatchQueue.main.async { [weak self] in guard let s = self else { return }; s.onDrop?(source, s.item) } }
}
