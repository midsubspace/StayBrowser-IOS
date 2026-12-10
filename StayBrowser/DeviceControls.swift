import UIKit
import AVFoundation
import MediaPlayer

extension Browser {
    var keepAwake: Bool { defaults.bool(forKey: "keepAwake") }
    var orientationMask: UIInterfaceOrientationMask {
        switch defaults.string(forKey: "orientationLock") {
        case "portrait": return .portrait
        case "landscape": return .landscape
        default: return .allButUpsideDown
        }
    }
    func applyDevicePreferences() {
        UIApplication.shared.isIdleTimerDisabled = keepAwake
        UIDevice.current.isBatteryMonitoringEnabled = true
    }
    func setOrientation(_ mode: String) {
        defaults.set(mode, forKey: "orientationLock")
        setNeedsUpdateOfSupportedInterfaceOrientations()
        presentedViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        view.window?.windowScene?.requestGeometryUpdate(.iOS(interfaceOrientations: orientationMask)) { _ in }
    }
    func setTorch(_ level: Float) throws {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch, device.isTorchAvailable else {
            throw NSError(domain: "StayBrowser", code: 1, userInfo: [NSLocalizedDescriptionKey: "Flashlight unavailable"])
        }
        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }
        if level <= 0 { device.torchMode = .off }
        else { try device.setTorchModeOn(level: min(level, AVCaptureDevice.maxAvailableTorchLevel)) }
    }
    @objc func deviceBackground() {
        UIApplication.shared.isIdleTimerDisabled = false
        try? setTorch(0)
    }
    @objc func deviceForeground() { applyDevicePreferences() }
}
extension Panel {
    func renderDeviceControls() {
        heading("Brightness")
        let label = UILabel()
        label.textColor = .white
        label.text = "\(Int(UIScreen.main.brightness * 100))%"
        stack.addArrangedSubview(label)
        let slider = UISlider()
        slider.value = Float(UIScreen.main.brightness)
        slider.addAction(UIAction { [weak slider, weak label] _ in
            guard let value = slider?.value else { return }
            UIScreen.main.brightness = CGFloat(value)
            label?.text = "\(Int(value * 100))%"
        }, for: .valueChanged)
        stack.addArrangedSubview(slider)
        let custom = browser.defaults.array(forKey: "customBrightness") as? [Double] ?? []
        for value in [0.0, 0.1, 0.25, 0.5, 0.75, 1.0] + custom {
            stack.addArrangedSubview(button("Brightness \(Int(value * 100))%", "sun.max") { [weak self] in
                UIScreen.main.brightness = CGFloat(value); self?.render()
            })
        }
        stack.addArrangedSubview(button("Save current brightness preset", "plus") { [weak self] in
            guard let s = self else { return }
            var values = s.browser.defaults.array(forKey: "customBrightness") as? [Double] ?? []
            let value = Double((UIScreen.main.brightness * 100).rounded()) / 100
            if !values.contains(value) && values.count < 20 { values.append(value) }
            s.browser.defaults.set(values, forKey: "customBrightness"); s.render()
        })
        stack.addArrangedSubview(button("Clear custom brightness presets", "trash") { [weak self] in
            self?.browser.defaults.removeObject(forKey: "customBrightness"); self?.render()
        })
        heading("Media volume")
        let volume = MPVolumeView()
        volume.showsRouteButton = false
        volume.heightAnchor.constraint(equalToConstant: 44).isActive = true
        stack.addArrangedSubview(volume)
        heading("Display and device")
        stack.addArrangedSubview(button(browser.keepAwake ? "Keep awake: On" : "Keep awake: Off", "eye") { [weak self] in
            guard let s = self else { return }
            s.browser.defaults.set(!s.browser.keepAwake, forKey: "keepAwake"); s.browser.applyDevicePreferences(); s.render()
        })
        for mode in ["automatic", "portrait", "landscape"] {
            stack.addArrangedSubview(button("Orientation: " + mode.capitalized, (browser.defaults.string(forKey: "orientationLock") ?? "automatic") == mode ? "checkmark.circle.fill" : "circle") { [weak self] in
                self?.browser.setOrientation(mode); self?.render()
            })
        }
        if AVCaptureDevice.default(for: .video)?.hasTorch == true {
            heading("Flashlight")
            for level: Float in [0, 0.25, 0.5, 1] {
                stack.addArrangedSubview(button(level == 0 ? "Flashlight off" : "Flashlight \(Int(level * 100))%", "flashlight.on.fill") { [weak self] in
                    guard let s = self else { return }
                    do { try s.browser.setTorch(level) }
                    catch {
                        let a = UIAlertController(title: "Flashlight", message: error.localizedDescription, preferredStyle: .alert)
                        a.addAction(UIAlertAction(title: "OK", style: .default)); s.present(a, animated: true)
                    }
                })
            }
        }
        heading("Device status")
        let device = UIDevice.current
        let status = UILabel()
        status.textColor = .white
        status.numberOfLines = 0
        let battery = device.batteryLevel < 0 ? "Unavailable" : "\(Int(device.batteryLevel * 100))%"
        let charging = device.batteryState == .charging || device.batteryState == .full
        let format = DateFormatter()
        format.dateFormat = browser.defaults.bool(forKey: "clock24") ? "HH:mm" : "h:mm a"
        status.text = "Battery: " + battery + (charging ? " (charging/full)" : "") + "\nTime: " + format.string(from: Date()) + "\nGuided Access: " + (UIAccessibility.isGuidedAccessEnabled ? "On" : "Off")
        stack.addArrangedSubview(status)
        stack.addArrangedSubview(button(browser.defaults.bool(forKey: "clock24") ? "Clock: 24-hour" : "Clock: 12-hour", "clock") { [weak self] in
            guard let s = self else { return }
            s.browser.defaults.set(!s.browser.defaults.bool(forKey: "clock24"), forKey: "clock24"); s.render()
        })
        stack.addArrangedSubview(button("Refresh device status", "arrow.clockwise") { [weak self] in self?.render() })
    }
}
