import UIKit
import RxSwift

final class AppCoordinator {
    private let window: UIWindow
    private let container: AppContainer
    private var authCoordinator: AuthCoordinator?
    private var mainCoordinator: MainCoordinator?
    private let disposeBag = DisposeBag()

    init(window: UIWindow, container: AppContainer) {
        self.window = window
        self.container = container
        container.sessionLifecycleStore.invalidated
            .observe(on: MainScheduler.instance)
            .subscribe(with: self) { owner, _ in
                owner.showAuthenticationFlow()
            }
            .disposed(by: disposeBag)
    }

    func start() {
        showAuthenticationFlow()
        window.makeKeyAndVisible()
    }

    private func showAuthenticationFlow() {
        let navigationController = AppNavigationController()
        let coordinator = AuthCoordinator(
            navigationController: navigationController,
            container: container,
            onAuthenticated: { [weak self] in
                guard let self = self else { return }
                self.showMainFlow()
            }
        )
        authCoordinator = coordinator
        mainCoordinator = nil
        window.rootViewController = navigationController
        coordinator.start()
    }

    private func showMainFlow() {
        let coordinator = MainCoordinator(
            container: container,
            onSessionEnded: { [weak self] in
                guard let self = self else { return }
                self.showAuthenticationFlow()
            }
        )
        mainCoordinator = coordinator
        authCoordinator = nil
        window.rootViewController = coordinator.makeRootViewController()
    }
}
