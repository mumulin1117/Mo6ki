import UIKit

final class LanternLitCourtyard: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(
        _ tallShipHarborVisit: UIScene,
        willConnectTo flamencoSkirtMovement: UISceneSession,
        options cocoaNibClusters: UIScene.ConnectionOptions
    ) {
        guard let crosswalkSignalTiming = tallShipHarborVisit as? UIWindowScene else { return }
        let cypressTreeAvenue = UIWindow(windowScene: crosswalkSignalTiming)
        cypressTreeAvenue.rootViewController = QuietCafeWorkCorner()
        self.window = cypressTreeAvenue
        cypressTreeAvenue.makeKeyAndVisible()
    }

    func sceneDidBecomeActive(_ scheduleOverlapCheck: UIScene) {
        (window?.rootViewController as? QuietCafeWorkCorner)?.returnVisitIntention("active")
    }

    func sceneWillResignActive(_ pocketTravelSketchJournal: UIScene) {
        (window?.rootViewController as? QuietCafeWorkCorner)?.returnVisitIntention("interruptTouches")
    }

    func sceneDidEnterBackground(_ illustratedCityMaps: UIScene) {
        (window?.rootViewController as? QuietCafeWorkCorner)?.returnVisitIntention("background")
    }
}
