import SafariServices
import UIKit

protocol AuthCoordinating: AnyObject {
    func showAccountConsent()
    func showEmailEntry()
    func showVerification(email: String, retryAfterSeconds: Int)
    func showSessionGate()
    func showProfileSetup(allowsBack: Bool)
    func showProfilePreferences(draft: ProfileBasicsDraft)
    func showAuthenticated()
    func showBirthDatePicker(
        selectedDate: Date?,
        onSelect: @escaping (Date) -> Void
    )
    func showWelcome()
    func showDocument(_ document: SettingsDocument)
    func goBack()
    func dismissDetail()
}

final class AuthCoordinator: AuthCoordinating {
    let navigationController: UINavigationController
    private let container: AppContainer
    private let onAuthenticated: () -> Void

    init(
        navigationController: UINavigationController,
        container: AppContainer,
        onAuthenticated: @escaping () -> Void
    ) {
        self.navigationController = navigationController
        self.container = container
        self.onAuthenticated = onAuthenticated
    }

    func start() {
        container.tokenStore.isAuthenticated ? showSessionGate() : showWelcome()
    }

    func showWelcome() {
        let controller = WelcomeViewController(
            viewModel: WelcomeViewModel(
                repository: container.authRepository,
                tokenStore: container.tokenStore,
                tokenDecoder: AppleIdentityTokenDecoder()
            ),
            coordinator: self
        )
        navigationController.setViewControllers([controller], animated: true)
    }

    func showEmailEntry() {
        let viewModel = EmailEntryViewModel(repository: container.authRepository)
        let controller = EmailEntryViewController(viewModel: viewModel, coordinator: self)
        navigationController.show(controller, sender: self)
    }

    func showAccountConsent() {
        let controller = AccountConsentViewController(
            viewModel: AccountConsentViewModel(),
            coordinator: self
        )
        navigationController.show(controller, sender: self)
    }

    func showDocument(_ document: SettingsDocument) {
        if let url = document.remoteURL {
            let controller = SFSafariViewController(url: url)
            controller.dismissButtonStyle = .close
            navigationController.showDetailViewController(controller, sender: self)
            return
        }
        navigationController.show(
            SettingsDocumentViewController(
                viewModel: SettingsDocumentViewModel(document: document)
            ),
            sender: self
        )
    }

    func showVerification(email: String, retryAfterSeconds: Int) {
        let viewModel = VerificationViewModel(
            email: email,
            initialRetryAfterSeconds: retryAfterSeconds,
            repository: container.authRepository,
            tokenStore: container.tokenStore,
            scheduler: container.mainScheduler
        )
        let controller = VerificationViewController(email: email, viewModel: viewModel, coordinator: self)
        navigationController.show(controller, sender: self)
    }

    func showAuthenticated() {
        onAuthenticated()
    }

    func showSessionGate() {
        let viewModel = SessionGateViewModel(
            repository: container.authRepository,
            tokenStore: container.tokenStore
        )
        let controller = SessionGateViewController(viewModel: viewModel, coordinator: self)
        navigationController.setViewControllers([controller], animated: false)
    }

    func showProfileSetup(allowsBack: Bool) {
        let viewModel = ProfileBasicsViewModel(repository: container.profileSetupRepository)
        let controller = ProfileBasicsViewController(
            viewModel: viewModel,
            imageLoader: container.remoteImageLoader,
            coordinator: self
        )
        if allowsBack {
            navigationController.show(controller, sender: self)
        } else {
            navigationController.setViewControllers([controller], animated: true)
        }
    }

    func showProfilePreferences(draft: ProfileBasicsDraft) {
        let viewModel = ProfilePreferencesViewModel(
            draft: draft,
            repository: container.profileSetupRepository
        )
        let controller = ProfilePreferencesViewController(
            viewModel: viewModel,
            coordinator: self
        )
        navigationController.show(controller, sender: self)
    }

    func showBirthDatePicker(
        selectedDate: Date?,
        onSelect: @escaping (Date) -> Void
    ) {
        let viewModel = BirthDatePickerViewModel(selectedDate: selectedDate)
        let controller = BirthDatePickerViewController(
            viewModel: viewModel,
            coordinator: self,
            onSelect: onSelect
        )
        controller.modalPresentationStyle = .pageSheet
        if let sheet = controller.sheetPresentationController {
            let birthDateDetent = UISheetPresentationController.Detent.custom(
                identifier: .init("birthDate")
            ) { context in
                context.maximumDetentValue * 0.9
            }
            sheet.detents = [birthDateDetent]
            sheet.prefersGrabberVisible = false
        }
        navigationController.showDetailViewController(controller, sender: self)
    }

    func goBack() {
        navigationController.popViewController(animated: true)
    }

    func dismissDetail() {
        navigationController.dismiss(animated: true)
    }
}
