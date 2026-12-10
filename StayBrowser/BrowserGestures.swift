import UIKit
import WebKit

enum BrowserGesture: String, CaseIterable {
    case topLeft, topRight, bottomLeft, bottomRight, twoTap, twoDoubleTap, swipeUp, swipeDown, swipeLeft, swipeRight, toolbarDoubleTap, toolbarSwipeUp, toolbarSwipeDown
    var title: String {
        switch self {
        case .topLeft: return "Top-left triple tap"
        case .topRight: return "Top-right triple tap"
        case .bottomLeft: return "Bottom-left triple tap"
        case .bottomRight: return "Bottom-right triple tap"
        case .twoTap: return "Two-finger tap"
        case .twoDoubleTap: return "Two-finger double tap"
        case .swipeUp: return "Two-finger swipe up"
        case .swipeDown: return "Two-finger swipe down"
        case .swipeLeft: return "Two-finger swipe left"
        case .swipeRight: return "Two-finger swipe right"
        case .toolbarDoubleTap: return "Toolbar two-finger double tap"
        case .toolbarSwipeUp: return "Toolbar swipe up"
        case .toolbarSwipeDown: return "Toolbar swipe down"
        }
    }
}
extension Browser {
    var gestureHoldDuration: Double { defaults.object(forKey: "gestureHoldDuration") as? Double ?? 0.5 }
    var gestureCornerSize: CGFloat { CGFloat(defaults.object(forKey: "gestureCornerSize") as? Double ?? 48) }
    var gestureHaptics: Bool { defaults.bool(forKey: "gestureHaptics") }
    func gestureAction(_ kind: BrowserGesture) -> NavigationAction {
        NavigationAction(rawValue: defaults.string(forKey: "gesture." + kind.rawValue) ?? "") ?? (kind == .topLeft ? .menu : .none)
    }
    func installCustomGestures() {
        for recognizer in customGestures { recognizer.view?.removeGestureRecognizer(recognizer) }
        customGestures.removeAll()
        gestureKinds.removeAll()
        for kind in BrowserGesture.allCases where gestureAction(kind) != .none {
            let recognizer: UIGestureRecognizer
            switch kind {
            case .topLeft, .topRight, .bottomLeft, .bottomRight, .twoTap, .twoDoubleTap, .toolbarDoubleTap:
                let tap = UITapGestureRecognizer(target: self, action: #selector(handleCustomGesture(_:)))
                tap.numberOfTapsRequired = [.topLeft, .topRight, .bottomLeft, .bottomRight].contains(kind) ? 3 : (kind == .twoTap ? 1 : 2)
                tap.numberOfTouchesRequired = [.twoTap, .twoDoubleTap, .toolbarDoubleTap].contains(kind) ? 2 : 1
                recognizer = tap
            default:
                let swipe = UISwipeGestureRecognizer(target: self, action: #selector(handleCustomGesture(_:)))
                swipe.numberOfTouchesRequired = [.toolbarSwipeUp, .toolbarSwipeDown].contains(kind) ? 1 : 2
                switch kind {
                case .swipeUp, .toolbarSwipeUp: swipe.direction = .up
                case .swipeDown, .toolbarSwipeDown: swipe.direction = .down
                case .swipeLeft: swipe.direction = .left
                default: swipe.direction = .right
                }
                recognizer = swipe
            }
            recognizer.delegate = self
            recognizer.cancelsTouchesInView = false
            let toolbar = [.toolbarDoubleTap, .toolbarSwipeUp, .toolbarSwipeDown].contains(kind)
            (toolbar ? chrome : view).addGestureRecognizer(recognizer)
            customGestures.append(recognizer)
            gestureKinds[ObjectIdentifier(recognizer)] = kind
        }
        if let single = customGestures.first(where: { gestureKinds[ObjectIdentifier($0)] == .twoTap }),
           let double = customGestures.first(where: { gestureKinds[ObjectIdentifier($0)] == .twoDoubleTap }) {
            single.require(toFail: double)
        }
    }
    @objc func handleCustomGesture(_ recognizer: UIGestureRecognizer) {
        guard recognizer.state == .recognized, let kind = gestureKinds[ObjectIdentifier(recognizer)] else { return }
        if gestureHaptics { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        performAction(gestureAction(kind).rawValue)
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let kind = gestureKinds[ObjectIdentifier(gestureRecognizer)] else { return true }
        let point = touch.location(in: view)
        let safe = view.bounds.inset(by: view.safeAreaInsets)
        let size = gestureCornerSize
        if [.toolbarDoubleTap, .toolbarSwipeUp, .toolbarSwipeDown].contains(kind) { return !chrome.isHidden }
        if !chrome.isHidden && chrome.frame.contains(point) { return false }
        if !floatingButton.isHidden && floatingButton.frame.contains(point) { return false }
        if chrome.isHidden && corner.frame.contains(point) { return false }
        switch kind {
        case .topLeft: return point.x <= safe.minX + size && point.y <= safe.minY + size
        case .topRight: return point.x >= safe.maxX - size && point.y <= safe.minY + size
        case .bottomLeft: return point.x <= safe.minX + size && point.y >= safe.maxY - size
        case .bottomRight: return point.x >= safe.maxX - size && point.y >= safe.maxY - size
        default: return true
        }
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        false
    }
}
