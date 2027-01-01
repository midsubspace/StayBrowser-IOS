import UIKit
import Security
import CommonCrypto
import LocalAuthentication

// Standard UI lock only; does not encrypt browser data.
final class AppLock {
    static let shared = AppLock()
    private let service = "StayBrowser.standardLock.v1"
    private var shield: UIWindow?
    private var context: LAContext?
    private var generation = UUID()
    private var failures = 0
    private var privacyCover: UIView?
    private var backgroundAt: Date?
    var delay: Int { UserDefaults.standard.integer(forKey: "standardLockDelay") }
    func obscure() {
        guard enabled, privacyCover == nil, let window = (UIApplication.shared.delegate as? AppDelegate)?.window else { return }
        let cover = UIView(frame: window.bounds); cover.backgroundColor = .black; cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]; window.addSubview(cover); privacyCover = cover
    }
    func background() { backgroundAt = Date(); if delay == 0 { lock() } }
    func foreground() { if let at = backgroundAt, Date().timeIntervalSince(at) >= Double(delay) { lock() }; backgroundAt = nil }
    func reveal() { privacyCover?.removeFromSuperview(); privacyCover = nil }
    private var retryAfter = Date.distantPast
    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "credential"]
    }
    private func read() -> (OSStatus, Data?) {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &result)
        return (status, result as? Data)
    }
    var enabled: Bool { read().0 != errSecItemNotFound || UserDefaults.standard.bool(forKey: "standardLockExpected") }
    var faceID: Bool { UserDefaults.standard.bool(forKey: "standardLockFaceID") }
    static func derive(_ password: String, salt: Data) -> Data? {
        let bytes = Array(password.utf8)
        var output = Data(count: 32)
        let count = output.count
        let status = output.withUnsafeMutableBytes { out in
            salt.withUnsafeBytes { s in
                bytes.withUnsafeBytes { p in
                    CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), p.baseAddress?.assumingMemoryBound(to: Int8.self), bytes.count, s.baseAddress?.assumingMemoryBound(to: UInt8.self), salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000, out.baseAddress?.assumingMemoryBound(to: UInt8.self), count)
                }
            }
        }
        return status == kCCSuccess ? output : nil
    }
    func setCredential(_ password: String) -> Bool {
        guard (4...128).contains(password.utf8.count) else { return false }
        var salt = Data(count: 32)
        let status = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 32, $0.baseAddress!) }
        guard status == errSecSuccess, let digest = Self.derive(password, salt: salt) else { return false }
        let value = salt + digest
        var q = query
        q[kSecValueData as String] = value
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let added = SecItemAdd(q as CFDictionary, nil)
        let saved = added == errSecSuccess || (added == errSecDuplicateItem && SecItemUpdate(query as CFDictionary, [kSecValueData as String: value] as CFDictionary) == errSecSuccess)
        if saved { UserDefaults.standard.set(true, forKey: "standardLockExpected") }
        return saved
    }
    func verify(_ password: String) -> Bool {
        guard password.utf8.count <= 128, let value = read().1, value.count == 64,
              let digest = Self.derive(password, salt: Data(value.prefix(32))) else { return false }
        return zip(digest, value.suffix(32)).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }
    func disable() -> Bool {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess else { return false }
        UserDefaults.standard.removeObject(forKey: "standardLockExpected")
        UserDefaults.standard.removeObject(forKey: "standardLockFaceID")
        return true
    }
    func lock() {
        guard enabled else { return }
        context?.invalidate(); context = nil; generation = UUID()
        if shield != nil { return }
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.windowLevel = .alert + 10
        let controller = LockScreen()
        w.rootViewController = controller
        shield = w
        w.makeKeyAndVisible()
        controller.setNeedsStatusBarAppearanceUpdate()
    }
    func unlock(_ password: String) -> Bool {
        guard Date() >= retryAfter else { return false }
        guard verify(password) else {
            failures += 1
            if failures >= 5 { retryAfter = Date().addingTimeInterval(30); failures = 0 }
            return false
        }
        finish(); return true
    }
    private func finish() {
        failures = 0; retryAfter = .distantPast
        shield?.isHidden = true; shield = nil
        (UIApplication.shared.delegate as? AppDelegate)?.window?.makeKeyAndVisible()
    }
    func biometric(_ completion: @escaping (Bool) -> Void) {
        guard faceID, shield != nil else { completion(false); return }
        let c = LAContext(); var error: NSError?
        guard c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else { completion(false); return }
        context?.invalidate(); context = c
        let token = generation
        c.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Unlock Aeternum Browser") { success, _ in
            DispatchQueue.main.async {
                guard self.generation == token, self.context === c, self.shield != nil else { return }
                self.context = nil
                if success { self.finish() }
                completion(success)
            }
        }
    }
}
final class LockScreen: UIViewController {
    override var prefersStatusBarHidden: Bool { true }
    override var preferredStatusBarUpdateAnimation: UIStatusBarAnimation { .none }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        let stack = UIStackView(); stack.axis = .vertical; stack.spacing = 16; stack.translatesAutoresizingMaskIntoConstraints = false
        let label = UILabel(); label.text = "Aeternum Browser locked"; label.textColor = .white; label.textAlignment = .center
        let field = UITextField(); field.isSecureTextEntry = true; field.borderStyle = .roundedRect; field.placeholder = "PIN or password"; field.textContentType = .password; field.autocorrectionType = .no; field.autocapitalizationType = .none
        let message = UILabel(); message.textColor = .white; message.numberOfLines = 0
        let unlock = UIButton(type: .system); unlock.setTitle("Unlock", for: .normal)
        unlock.addAction(UIAction { [weak field, weak message] _ in
            let value = field?.text ?? ""; field?.text = ""
            if !AppLock.shared.unlock(value) { message?.text = "Incorrect credential or temporarily locked. Try again." }
        }, for: .touchUpInside)
        [label, field, unlock, message].forEach { stack.addArrangedSubview($0) }
        if AppLock.shared.faceID {
            let face = UIButton(type: .system); face.setTitle("Use Face ID / Touch ID", for: .normal)
            face.addAction(UIAction { [weak message] _ in AppLock.shared.biometric { if !$0 { message?.text = "Biometric authentication failed. Enter your credential." } } }, for: .touchUpInside)
            stack.addArrangedSubview(face)
        }
        view.addSubview(stack)
        NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 24), stack.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -24), stack.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor)])
    }
}
extension Panel {
    func renderAppLock() {
        let lock = AppLock.shared
        aboutText("Optional standard app lock. This protects the interface, not stored browser data. Keep your credential safe.")
        stack.addArrangedSubview(button(lock.enabled ? "Replace PIN or password" : "Enable app lock", "lock") { [weak self] in
            guard let self else { return }
            let a = UIAlertController(title: "Set credential", message: "Use at least four characters. No recovery is available in this candidate.", preferredStyle: .alert)
            for placeholder in (lock.enabled ? ["Current credential", "New PIN or password", "Confirm credential"] : ["New PIN or password", "Confirm credential"]) {
                a.addTextField { $0.placeholder = placeholder; $0.isSecureTextEntry = true; $0.autocorrectionType = .no; $0.autocapitalizationType = .none }
            }
            a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            a.addAction(UIAlertAction(title: "Save", style: .default) { [weak self, weak a] _ in
                let fields = a?.textFields ?? []
                if lock.enabled && !lock.verify(fields.first?.text ?? "") { self?.lockError(); return }
                let value = fields.dropLast().last?.text ?? ""
                guard value == fields.last?.text, lock.setCredential(value) else { self?.lockError(); return }
                self?.render()
            })
            self.present(a, animated: true)
        })
        if lock.enabled {
            stack.addArrangedSubview(button(lock.faceID ? "Biometrics: On" : "Biometrics: Off", "faceid") { [weak self] in
                if !lock.faceID {
                    var error: NSError?
                    guard LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else { self?.lockError(); return }
                }
                UserDefaults.standard.set(!lock.faceID, forKey: "standardLockFaceID"); self?.render()
            })
            for (seconds, title) in [(0, "Immediately"), (30, "30 seconds"), (60, "1 minute"), (300, "5 minutes")] {
                stack.addArrangedSubview(button("Auto-lock: " + title, lock.delay == seconds ? "checkmark.circle.fill" : "circle") { [weak self] in UserDefaults.standard.set(seconds, forKey: "standardLockDelay"); self?.render() })
            }
            stack.addArrangedSubview(button("Lock now", "lock.fill") { AppLock.shared.lock() })
            stack.addArrangedSubview(button("Disable app lock", "lock.open") { [weak self] in
                let a = UIAlertController(title: "Disable app lock?", message: "Browser data will remain intact.", preferredStyle: .alert)
                a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
                a.addTextField { $0.placeholder = "Current credential"; $0.isSecureTextEntry = true }
                a.addAction(UIAlertAction(title: "Disable", style: .destructive) { [weak self, weak a] _ in if lock.verify(a?.textFields?.first?.text ?? "") && lock.disable() { self?.render() } else { self?.lockError() } })
                self?.present(a, animated: true)
            })
        }
    }
    private func lockError() {
        let a = UIAlertController(title: "Security setting not saved", message: "Check the credential or device authentication availability.", preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .default)); present(a, animated: true)
    }
}
