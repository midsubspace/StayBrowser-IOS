import UIKit
import WebKit

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func applicationWillResignActive(_ application: UIApplication) { AppLock.shared.obscure() }
    func applicationDidEnterBackground(_ application: UIApplication) { AppLock.shared.background() }
    func applicationWillEnterForeground(_ application: UIApplication) { AppLock.shared.foreground() }
    func applicationDidBecomeActive(_ application: UIApplication) { AppLock.shared.reveal() }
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

