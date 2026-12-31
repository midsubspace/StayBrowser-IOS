import UIKit
import WebKit

extension Browser {
    func setToolbar(_ visible: Bool) {
        cancelAutoHide()
        defaults.set(visible, forKey: "toolbarVisible")
        applyToolbarVisibility(visible)
    }
    func applyToolbarVisibility(_ visible: Bool) {
        chrome.isHidden = !visible
        corner.isHidden = visible
        let top = toolbarAppearance.top
        NSLayoutConstraint.deactivate(pageTops + pageBottoms)
        pageTops = tabs.map { $0.topAnchor.constraint(equalTo: visible && top ? chrome.bottomAnchor : view.topAnchor) }
        pageBottoms = tabs.map { $0.bottomAnchor.constraint(equalTo: visible && !top ? chrome.topAnchor : view.bottomAnchor) }
        NSLayoutConstraint.activate(pageTops + pageBottoms)
        updateFloatingNavigation()
        updateChrome()
    }
    func updateChrome() {
        guard !tabs.isEmpty else { return }
        chrome.accessibilityLabel = currentIsPrivate ? "Private browsing toolbar" : "Browser toolbar"
        if currentIsPrivate { chrome.layer.borderColor = UIColor.systemPurple.cgColor; chrome.layer.borderWidth = 2 } else { chrome.layer.borderColor = UIColor.white.withAlphaComponent(0.2).cgColor; chrome.layer.borderWidth = toolbarAppearance.border ? 1 : 0 }
        if !addressField.isFirstResponder { addressField.text = current.url?.absoluteString ?? "" }
        if let scroll = chrome.arrangedSubviews.first as? UIScrollView,
           let row = scroll.subviews.first(where: { $0 is UIStackView }) as? UIStackView {
            for case let b as UIButton in row.arrangedSubviews where b.tag == NavigationButton.allCases.firstIndex(of: .tabs) {
                toolbarAppearance.style(b, binding: navigationConfiguration.binding(.tabs), count: tabs.count)
            }
        }
    }
    @objc func goAddress() {
        searchOrNavigate(addressField.text ?? "")
        addressField.resignFirstResponder()
    }
    func setupChrome() {
        chrome.axis = .vertical
        chrome.spacing = 6
        chrome.backgroundColor = UIColor(red: 0.025, green: 0.055, blue: 0.09, alpha: 1)
        chrome.isLayoutMarginsRelativeArrangement = true
        chrome.layoutMargins = UIEdgeInsets(top: 8, left: 12, bottom: 4, right: 12)
        chrome.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(chrome)
        NSLayoutConstraint.activate([chrome.leadingAnchor.constraint(equalTo: view.leadingAnchor), chrome.trailingAnchor.constraint(equalTo: view.trailingAnchor)])
        addressField.delegate = self
        addressField.backgroundColor = UIColor(white: 0.18, alpha: 1)
        addressField.layer.cornerRadius = 20
        addressField.textColor = .white
        addressField.placeholder = "Website address"
        addressField.keyboardType = .URL
        addressField.autocapitalizationType = .none
        addressField.autocorrectionType = .no
        addressField.returnKeyType = .go
        addressField.clearButtonMode = .whileEditing
        addressField.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        addressField.leftViewMode = .always
        addressField.heightAnchor.constraint(equalToConstant: 44).isActive = true
        addressField.addTarget(self, action: #selector(goAddress), for: .editingDidEndOnExit)
        rebuildToolbar()
    }
    func rebuildToolbar() {
        configureFloatingHold()
        let appearance = toolbarAppearance
        chromePosition?.isActive = false
        chromePosition = appearance.top ? chrome.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor) : chrome.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        chromePosition?.isActive = true
        appearance.style(chrome)
        for child in chrome.arrangedSubviews {
            chrome.removeArrangedSubview(child)
            child.removeFromSuperview()
        }
        let scroll = UIScrollView()
        scroll.showsHorizontalScrollIndicator = false
        scroll.heightAnchor.constraint(equalToConstant: max(23, appearance.height - 12)).isActive = true
        let row = UIStackView()
        row.distribution = .fillEqually
        row.spacing = appearance.spacing
        row.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            row.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            row.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            row.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
            row.widthAnchor.constraint(greaterThanOrEqualTo: scroll.frameLayoutGuide.widthAnchor)
        ])
        for binding in navigationConfiguration.buttons {
            let b = UIButton(type: .system)
            appearance.style(b, binding: binding, count: tabs.count)
            b.accessibilityLabel = binding.tap.title
            b.accessibilityHint = binding.hold == .none ? nil : "Hold: " + binding.hold.title
            b.tag = NavigationButton.allCases.firstIndex(of: binding.button) ?? 0
            b.widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            b.addAction(UIAction { [weak self] _ in self?.performButton(binding.button) }, for: .touchUpInside)
            if binding.hold != .none {
                let hold = UILongPressGestureRecognizer(target: self, action: #selector(toolbarHold(_:)))
                hold.minimumPressDuration = gestureHoldDuration
                hold.cancelsTouchesInView = true
                b.addGestureRecognizer(hold)
            }
            row.addArrangedSubview(b)
        }
        chrome.addArrangedSubview(scroll)
        setToolbar(toolbarVisible)
    }
    @objc func toolbarHold(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, let index = gesture.view?.tag,
              NavigationButton.allCases.indices.contains(index) else { return }
        performButton(NavigationButton.allCases[index], hold: true)
    }
}
