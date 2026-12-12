import UIKit
import WebKit

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func applicationDidEnterBackground(_ application: UIApplication) { AppLock.shared.lock() }
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        (window?.rootViewController as? Browser)?.orientationMask ?? .allButUpsideDown
    }
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.rootViewController = Browser()
        w.makeKeyAndVisible()
        window = w
        AppLock.shared.lock()
        return true
    }
}

