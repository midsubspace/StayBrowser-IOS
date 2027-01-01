import UIKit
import MediaPlayer
import AVFoundation

extension Panel {
    static var quickDefaults: [String] { ["status","brightness","presets","volume","awake","torch","orientation","toolbar","statusbar","refresh","home","newtab","save","history"] }
    static var quickAvailable: [String] { quickDefaults + ["translate","originalText","translateSelection","cancelTranslation","darkMode","darkSettings","saveReading","restoreReading","readingManager","websiteSizing","desktopMode","clipboard"] }
    var quickItems: [String] {
        let saved = browser.defaults.stringArray(forKey: "quickItems") ?? Self.quickDefaults
        return saved.filter { Self.quickAvailable.contains($0) }
    }
    func quickTitle(_ key: String) -> String {
        ["status":"Device status","brightness":"Brightness","presets":"Brightness presets","volume":"Media volume","awake":"Keep awake","torch":"Flashlight","orientation":"Orientation","toolbar":"Toolbar visibility","statusbar":"Status bar"][key] ?? NavigationAction(rawValue: key)?.title ?? key
    }
    func renderQuick() {
        heading("Quick controls")
        row([button("Done","xmark") { [weak self] in self?.dismiss(animated: true) }, button("Customize","slider.horizontal.3") { [weak self] in self?.quickEditing = true; self?.render() }])
        if quickEditing { renderQuickEditor(); return }
        for key in quickItems {
            switch key {
            case "status":
                let label = UILabel()
                label.textColor = .white
                label.numberOfLines = 0
                stack.addArrangedSubview(label)
                updateQuickStatus(label)
                quickTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self, weak label] _ in
                    guard let label = label else { return }
                    self?.updateQuickStatus(label)
                }
            case "brightness":
                heading("Brightness")
                let slider = UISlider()
                slider.value = Float(UIScreen.main.brightness)
                slider.accessibilityLabel = "Brightness"
                slider.addAction(UIAction { [weak slider] _ in if let value = slider?.value { UIScreen.main.brightness = CGFloat(value) } }, for: .valueChanged)
                stack.addArrangedSubview(slider)
            case "presets":
                heading("Brightness presets")
                let values = [0.0,0.1,0.25,0.5,0.75,1.0] + (browser.defaults.array(forKey: "customBrightness") as? [Double] ?? [])
                for value in values {
                    stack.addArrangedSubview(button("\(Int(value * 100))%", "sun.max") { [weak self] in UIScreen.main.brightness = CGFloat(value); self?.render() })
                }
            case "volume":
                heading("Media volume")
                let volume = MPVolumeView()
                volume.showsRouteButton = false
                volume.heightAnchor.constraint(equalToConstant: 44).isActive = true
                stack.addArrangedSubview(volume)
            case "awake":
                stack.addArrangedSubview(button(browser.keepAwake ? "Keep awake: On" : "Keep awake: Off","eye") { [weak self] in
                    guard let s = self else { return }
                    s.browser.defaults.set(!s.browser.keepAwake, forKey: "keepAwake"); s.browser.applyDevicePreferences(); s.render()
                })
            case "torch":
                if AVCaptureDevice.default(for: .video)?.hasTorch == true {
                    row([button("Torch off","flashlight.off.fill") { [weak self] in self?.quickTorch(0) },button("Torch on","flashlight.on.fill") { [weak self] in self?.quickTorch(1) }])
                }
            case "orientation":
                heading("Orientation")
                for mode in ["automatic","portrait","landscape"] {
                    stack.addArrangedSubview(button(mode.capitalized, (browser.defaults.string(forKey: "orientationLock") ?? "automatic") == mode ? "checkmark.circle.fill" : "circle") { [weak self] in self?.browser.setOrientation(mode); self?.render() })
                }
            case "toolbar":
                stack.addArrangedSubview(button(browser.toolbarVisible ? "Hide toolbar" : "Show toolbar","rectangle.bottomthird.inset.filled") { [weak self] in
                    guard let s = self else { return }; s.browser.setToolbar(!s.browser.toolbarVisible); s.render()
                })
            case "statusbar":
                stack.addArrangedSubview(button(browser.showStatus ? "Hide status bar" : "Show status bar","iphone") { [weak self] in
                    guard let s = self else { return }; s.browser.defaults.set(!s.browser.showStatus, forKey: "showStatus"); s.setNeedsStatusBarAppearanceUpdate(); s.browser.setNeedsStatusBarAppearanceUpdate(); s.render()
                })
            default:
                if let action = NavigationAction(rawValue: key) {
                    stack.addArrangedSubview(button(action.title, NavigationButton(rawValue: key)?.symbol ?? "arrow.right") { [weak self] in
                        guard let s = self else { return }
                        let browser = s.browser
                        s.dismiss(animated: true) { browser.performAction(action.rawValue) }
                    })
                }
            }
        }
    }
    func quickTorch(_ level: Float) {
        do { try browser.setTorch(level) } catch {
            let a = UIAlertController(title: "Flashlight", message: error.localizedDescription, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "OK", style: .default)); present(a, animated: true)
        }
    }
    func updateQuickStatus(_ label: UILabel) {
        let device = UIDevice.current
        let battery = device.batteryLevel < 0 ? "Unavailable" : "\(Int(device.batteryLevel * 100))%"
        let charging = device.batteryState == .charging || device.batteryState == .full
        let formatter = DateFormatter()
        formatter.dateFormat = browser.defaults.bool(forKey: "clock24") ? "HH:mm" : "h:mm a"
        label.text = formatter.string(from: Date()) + "  ·  Battery: " + battery + (charging ? " ⚡" : "") + "\nGuided Access: " + (UIAccessibility.isGuidedAccessEnabled ? "On" : "Off")
    }
    func renderQuickEditor() {
        if !settingsOnly { stack.addArrangedSubview(button("Finish customization","checkmark") { [weak self] in self?.quickEditing = false; self?.render() }) }
        let items = quickItems
        for (index,key) in items.enumerated() {
            stack.addArrangedSubview(button("\(index + 1). " + quickTitle(key),"line.3.horizontal") { [weak self] in
                guard let s = self else { return }
                let a = UIAlertController(title: s.quickTitle(key), message: nil, preferredStyle: .alert)
                if index > 0 { a.addAction(UIAlertAction(title: "Move up", style: .default) { _ in var next = items; next.swapAt(index,index-1); s.saveQuick(next) }) }
                if index+1 < items.count { a.addAction(UIAlertAction(title: "Move down", style: .default) { _ in var next = items; next.swapAt(index,index+1); s.saveQuick(next) }) }
                a.addAction(UIAlertAction(title: "Hide", style: .destructive) { _ in s.saveQuick(items.filter { $0 != key }) })
                a.addAction(UIAlertAction(title: "Cancel", style: .cancel)); s.present(a, animated: true)
            })
        }
        for key in Self.quickAvailable where !items.contains(key) {
            stack.addArrangedSubview(button("Add " + quickTitle(key),"plus") { [weak self] in self?.saveQuick(items + [key]) })
        }
        stack.addArrangedSubview(button("Reset quick controls","arrow.counterclockwise") { [weak self] in self?.saveQuick(Self.quickDefaults) })
    }
    func saveQuick(_ items: [String]) { browser.defaults.set(items, forKey: "quickItems"); render() }
}
