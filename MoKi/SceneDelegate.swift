import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.rootViewController = WebViewController()
        self.window = window
        window.makeKeyAndVisible()
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        (window?.rootViewController as? WebViewController)?.send("active")
    }

    func sceneWillResignActive(_ scene: UIScene) {
        (window?.rootViewController as? WebViewController)?.send("interruptTouches")
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        (window?.rootViewController as? WebViewController)?.send("background")
    }
}
