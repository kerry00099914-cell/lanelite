import UIKit

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        UITextField.appearance(whenContainedInInstancesOf: [UISearchBar.self]).textColor = .white
        window = UIWindow(frame: UIScreen.main.bounds)
        window?.backgroundColor = LaneTheme.background
        window?.rootViewController = UINavigationController(rootViewController: PlayerViewController())
        window?.makeKeyAndVisible()
        return true
    }
}
