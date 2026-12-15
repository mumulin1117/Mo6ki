import UIKit

final class MainTabBarController: UITabBarController {
    init(
        discoverController: UIViewController,
        friendsController: UIViewController,
        chatsController: UIViewController,
        profileController: UIViewController
    ) {
        super.init(nibName: nil, bundle: nil)

        discoverController.tabBarItem = Self.makeTabBarItem(
            normalImageName: "tab_dinners_normal",
            selectedImageName: "tab_dinners_selected",
            accessibilityLabel: "Descubrir",
            tag: 0
        )
        friendsController.tabBarItem = Self.makeTabBarItem(
            normalImageName: "tab_friends_normal",
            selectedImageName: "tab_friends_selected",
            accessibilityLabel: "Amistades",
            tag: 1
        )
        chatsController.tabBarItem = Self.makeTabBarItem(
            normalImageName: "tab_chats_normal",
            selectedImageName: "tab_chats_selected",
            accessibilityLabel: "Mensajes",
            tag: 2
        )
        profileController.tabBarItem = Self.makeTabBarItem(
            normalImageName: "tab_you_normal",
            selectedImageName: "tab_you_selected",
            accessibilityLabel: "Perfil",
            tag: 3
        )

        viewControllers = [
            discoverController,
            friendsController,
            chatsController,
            profileController
        ]
        selectedIndex = 0
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        if #available(iOS 18.0, *) {
            mode = .tabBar
        }
        if #available(iOS 26.0, *) {
            tabBarMinimizeBehavior = .never
        }
        configureTabBarAppearance()
    }

    private func configureTabBarAppearance() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = .black
        appearance.shadowColor = .clear
        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance
    }

    private static func makeTabBarItem(
        normalImageName: String,
        selectedImageName: String,
        accessibilityLabel: String,
        tag: Int
    ) -> UITabBarItem {
        let item = UITabBarItem(
            title: nil,
            image: UIImage(named: normalImageName)?.withRenderingMode(.alwaysOriginal),
            selectedImage: UIImage(named: selectedImageName)?.withRenderingMode(.alwaysOriginal)
        )
        item.accessibilityLabel = accessibilityLabel
        item.tag = tag
        return item
    }
}
