import UIKit
import WebKit

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    private var retainedPersonal: Browser?
    var hiddenMode: Bool { UserDefaults.standard.bool(forKey:"hiddenMode") }
    func applicationDidEnterBackground(_ application: UIApplication) {
        if hiddenMode { openTemporarySession() } else { AppLock.shared.lock() }
    }
    func openTemporarySession() {
        guard let window else { return }
        if let browser = window.rootViewController as? Browser {
            browser.saveOnBackground()
            browser.cancelPageTranslation()
            browser.readingTimer?.invalidate(); browser.readingTimer = nil
            browser.cancelAutoHide()
            browser.view.endEditing(true)
            browser.dismiss(animated: false)
            for web in browser.tabs {
                web.stopLoading()
                web.pauseAllMediaPlayback(completionHandler: nil)
                web.setAllMediaPlaybackSuspended(true, completionHandler: nil)
            }
            retainedPersonal = browser
        }
        (window.rootViewController as? TemporaryBrowser)?.discard()
        window.rootViewController = TemporaryBrowser()
    }
    func openPersonalSession() {
        guard let window, let temporary = window.rootViewController as? TemporaryBrowser else { return }
        temporary.discard()
        let browser = retainedPersonal ?? Browser()
        retainedPersonal = nil
        window.rootViewController = browser
        for web in browser.tabs { web.setAllMediaPlaybackSuspended(false, completionHandler: nil) }
        browser.startReadingTimer()
    }
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        (window?.rootViewController as? Browser)?.orientationMask ?? .allButUpsideDown
    }
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.rootViewController = hiddenMode ? TemporaryBrowser() : Browser()
        w.makeKeyAndVisible()
        window = w
        if !hiddenMode { AppLock.shared.lock() }
        return true
    }
}

