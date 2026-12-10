import UIKit
import WebKit

extension Browser {
    var autoHideToolbar: Bool { defaults.bool(forKey: "autoHideToolbar") }
    var floatingEnabled: Bool { defaults.bool(forKey: "floatingEnabled") }
    var hideDelay: Double { defaults.object(forKey: "toolbarHideDelay") as? Double ?? 0.5 }
    var floatingSize: CGFloat { CGFloat(defaults.object(forKey: "floatingSize") as? Double ?? 48) }
    var floatingOpacity: CGFloat { CGFloat(defaults.object(forKey: "floatingOpacity") as? Double ?? 0.8) }

    var floatingHoldAction: NavigationAction { NavigationAction(rawValue: defaults.string(forKey: "floatingHoldAction") ?? "") ?? .quick }
    func configureFloatingHold() {
        for recognizer in floatingButton.gestureRecognizers ?? [] where recognizer is UILongPressGestureRecognizer { floatingButton.removeGestureRecognizer(recognizer) }
        floatingButton.accessibilityHint = floatingHoldAction == .none ? nil : "Hold: " + floatingHoldAction.title
        guard floatingHoldAction != .none else { return }
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(floatingHold(_:)))
        hold.minimumPressDuration = gestureHoldDuration
        hold.cancelsTouchesInView = true
        floatingButton.addGestureRecognizer(hold)
    }
    @objc func floatingHold(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        performAction(floatingHoldAction.rawValue)
    }
    func setupFloatingNavigation() {
        floatingButton.setImage(UIImage(systemName: "ellipsis"), for: .normal)
        floatingButton.tintColor = .white
        floatingButton.backgroundColor = .darkGray
        floatingButton.accessibilityLabel = "Open browser menu"
        floatingButton.addTarget(self, action: #selector(revealNavigation), for: .touchUpInside)
        floatingButton.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(moveFloatingNavigation(_:))))
        configureFloatingHold()
        view.addSubview(floatingButton)
        updateFloatingNavigation()
    }
    func updateFloatingNavigation() {
        guard floatingButton.superview != nil else { return }
        floatingButton.isHidden = !floatingEnabled || !chrome.isHidden
        floatingButton.setImage(UIImage(systemName: currentIsPrivate ? "eye.slash" : "ellipsis"), for: .normal)
        floatingButton.alpha = floatingOpacity
        floatingButton.bounds = CGRect(x: 0, y: 0, width: floatingSize, height: floatingSize)
        floatingButton.layer.cornerRadius = floatingSize / 2
        let safe = view.bounds.inset(by: view.safeAreaInsets)
        let x = CGFloat(defaults.object(forKey: "floatingX") as? Double ?? 0.9)
        let y = CGFloat(defaults.object(forKey: "floatingY") as? Double ?? 0.8)
        let half = floatingSize / 2
        floatingButton.center = CGPoint(x: safe.minX + half + max(0, safe.width - floatingSize) * x,
                                       y: safe.minY + half + max(0, safe.height - floatingSize) * y)
        view.bringSubviewToFront(floatingButton)
        if corner.superview != nil && !corner.isHidden { view.bringSubviewToFront(corner) }
    }
    @objc func moveFloatingNavigation(_ gesture: UIPanGestureRecognizer) {
        let safe = view.bounds.inset(by: view.safeAreaInsets)
        let half = floatingSize / 2
        let point = gesture.location(in: view)
        let x = min(1, max(0, (point.x - safe.minX - half) / max(1, safe.width - floatingSize)))
        let y = min(1, max(0, (point.y - safe.minY - half) / max(1, safe.height - floatingSize)))
        defaults.set(Double(x), forKey: "floatingX")
        defaults.set(Double(y), forKey: "floatingY")
        updateFloatingNavigation()
    }
    func cancelAutoHide() {
        pendingToolbarHide?.cancel()
        pendingToolbarHide = nil
    }
    @objc func trackBrowserScroll(_ gesture: UIPanGestureRecognizer) {
        guard gesture.numberOfTouches <= 1, autoHideToolbar, toolbarVisible, presentedViewController == nil,
              tabs.indices.contains(selected), gesture.view === current.scrollView else { return }
        if gesture.state == .began { scrollDirection = 0; cancelAutoHide() }
        guard gesture.state == .changed else { return }
        let velocity = gesture.velocity(in: gesture.view)
        guard abs(velocity.y) > 100, abs(velocity.y) > abs(velocity.x) else { return }
        let direction = velocity.y < 0 ? -1 : 1
        guard direction != scrollDirection else { return }
        scrollDirection = direction
        cancelAutoHide()
        if direction > 0 {
            applyToolbarVisibility(true)
        } else if !chrome.isHidden {
            let work = DispatchWorkItem { [weak self] in
                guard let s = self, s.autoHideToolbar, s.toolbarVisible, s.presentedViewController == nil else { return }
                s.applyToolbarVisibility(false)
            }
            pendingToolbarHide = work
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, hideDelay), execute: work)
        }
    }
}
