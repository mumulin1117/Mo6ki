import SafariServices
import UIKit

final class MainCoordinator {
    private let container: AppContainer
    private let onSessionEnded: () -> Void
    private weak var discoverNavigationController: AppNavigationController?
    private weak var friendsNavigationController: AppNavigationController?
    private weak var chatsNavigationController: AppNavigationController?
    private weak var profileNavigationController: AppNavigationController?
    private weak var activeChatNavigationController: AppNavigationController?
    private weak var activeCallNavigationController: AppNavigationController?

    init(container: AppContainer, onSessionEnded: @escaping () -> Void = {}) {
        self.container = container
        self.onSessionEnded = onSessionEnded
    }

    func makeRootViewController() -> MainTabBarController {
        let discoverViewModel = DiscoverViewModel(
            repository: container.discoverRepository,
            filterStore: container.discoverFilterStore
        )
        let discoverController = DiscoverViewController(
            viewModel: discoverViewModel,
            imageLoader: container.remoteImageLoader,
            coordinator: self
        )
        let discoverNavigationController = AppNavigationController(
            rootViewController: discoverController
        )
        self.discoverNavigationController = discoverNavigationController
        let friendsController = FriendsViewController(
            viewModel: FriendsViewModel(
                repository: container.friendsRepository,
                refreshStore: container.friendsRefreshStore
            ),
            imageLoader: container.remoteImageLoader,
            coordinator: self
        )
        let friendsNavigationController = AppNavigationController(
            rootViewController: friendsController
        )
        self.friendsNavigationController = friendsNavigationController
        let chatsController = ChatsViewController(
            viewModel: ChatsViewModel(repository: container.chatRepository),
            imageLoader: container.remoteImageLoader,
            coordinator: self
        )
        let chatsNavigationController = AppNavigationController(rootViewController: chatsController)
        self.chatsNavigationController = chatsNavigationController
        let profileController = ProfileViewController(
            viewModel: ProfileViewModel(repository: container.authRepository),
            imageLoader: container.remoteImageLoader,
            coordinator: self
        )
        let profileNavigationController = AppNavigationController(
            rootViewController: profileController
        )
        self.profileNavigationController = profileNavigationController

        return MainTabBarController(
            discoverController: discoverNavigationController,
            friendsController: friendsNavigationController,
            chatsController: chatsNavigationController,
            profileController: profileNavigationController
        )
    }

}

extension MainCoordinator: ProfileCoordinating {
    func handleProfileRoute(_ route: ProfileRoute) {
        switch route {
        case .editProfile:
            let controller = EditProfileViewController(
                viewModel: EditProfileViewModel(
                    repository: container.authRepository,
                    interestRepository: container.profileSetupRepository,
                    permissionAuthorizer: container.mediaPermissionAuthorizer
                ),
                imageLoader: container.remoteImageLoader,
                coordinator: self
            )
            profileNavigationController?.show(controller, sender: self)
        case .myDinners:
            let controller = MyDinnersViewController(
                viewModel: MyDinnersViewModel(repository: container.discoverRepository),
                imageLoader: container.remoteImageLoader,
                coordinator: self
            )
            profileNavigationController?.show(controller, sender: self)
        case .coins:
            let controller = CoinViewController(
                viewModel: CoinViewModel(
                    repository: container.coinRepository,
                    refreshStore: container.coinRefreshStore
                ),
                coordinator: self
            )
            profileNavigationController?.show(controller, sender: self)
        case .dinnerPreferences:
            let controller = DinnerPreferencesViewController(
                viewModel: DinnerPreferencesViewModel(
                    repository: container.profileSetupRepository
                ),
                imageLoader: container.remoteImageLoader,
                coordinator: self
            )
            profileNavigationController?.show(controller, sender: self)
        case .settings:
            showSettings()
        case .safetyAndSupport:
            showSafetyAndSupport()
        case .aboutMo6ki:
            profileNavigationController?.show(
                AboutMo6kiViewController(viewModel: AboutMo6kiViewModel()),
                sender: self
            )
        }
    }

    private func showSettings() {
        let controller = SettingsViewController(
            viewModel: SettingsViewModel(store: container.settingsStore),
            coordinator: self
        )
        profileNavigationController?.show(controller, sender: self)
    }

    private func showSafetyAndSupport() {
        let controller = SafetySupportViewController(
            viewModel: SafetySupportViewModel(),
            coordinator: self
        )
        profileNavigationController?.show(controller, sender: self)
    }
}

extension MainCoordinator: SettingsCoordinating, SafetySupportCoordinating {
    func handleSettingsRoute(_ route: SettingsRoute) {
        switch route {
        case .blockedPeople:
            let controller = BlockedPeopleSheetViewController(
                viewModel: BlockedPeopleViewModel(
                    store: container.settingsStore,
                    repository: container.friendsRepository
                ),
                onClose: { [weak self] in
                    guard let self = self else { return }
                    self.profileNavigationController?.dismiss(animated: true)
                }
            )
            configureSheet(
                controller, heightRatio: 0.62, maximumHeight: 570, identifier: "blockedPeople"
            )
            profileNavigationController?.showDetailViewController(controller, sender: self)
        case let .document(document):
            if let url = document.remoteURL {
                let controller = SFSafariViewController(url: url)
                controller.dismissButtonStyle = .close
                profileNavigationController?.showDetailViewController(controller, sender: self)
                return
            }
            profileNavigationController?.show(
                SettingsDocumentViewController(
                    viewModel: SettingsDocumentViewModel(document: document)
                ),
                sender: self
            )
        case .contactSupport:
            showContactSupport()
        case .signOutConfirmation:
            showAccountConfirmation(.signOut)
        case .deleteAccountConfirmation:
            showAccountConfirmation(.deleteAccount)
        }
    }

    func handleSafetySupportRoute(_ route: SafetySupportRoute) {
        switch route {
        case .contactSupport:
            showContactSupport()
        case .savedRequests:
            profileNavigationController?.show(
                SavedRequestsViewController(
                    viewModel: SavedRequestsViewModel(store: container.settingsStore)
                ),
                sender: self
            )
        }
    }

    private func showContactSupport() {
        let controller = ContactSupportSheetViewController(
            viewModel: ContactSupportViewModel(store: container.settingsStore),
            onRoute: { [weak self] _ in
                guard let self = self else { return }
                self.profileNavigationController?.dismiss(animated: true)
            }
        )
        configureSheet(
            controller, heightRatio: 0.72, maximumHeight: 670, identifier: "contactSupport"
        )
        profileNavigationController?.showDetailViewController(controller, sender: self)
    }

    private func showAccountConfirmation(_ kind: AccountConfirmationKind) {
        let controller = AccountConfirmationSheetViewController(
            viewModel: AccountConfirmationViewModel(
                kind: kind,
                repository: container.authRepository,
                tokenStore: container.tokenStore,
                settingsStore: container.settingsStore
            ),
            onRoute: { [weak self] route in
                guard let self = self else { return }
                switch route {
                case .close:
                    self.profileNavigationController?.dismiss(animated: true)
                case .completed:
                    self.profileNavigationController?.dismiss(animated: false) { [weak self] in
                        guard let self = self else { return }
                        self.onSessionEnded()
                    }
                }
            }
        )
        let identifier: String
        if case .deleteAccount = kind {
            identifier = "deleteAccount"
        } else {
            identifier = "signOut"
        }
        configureContentFittingSheet(
            controller,
            on: profileNavigationController,
            identifier: identifier
        )
        profileNavigationController?.showDetailViewController(controller, sender: self)
    }

    private func showReportConcern(
        planID: UUID? = nil,
        userBusinessID: Int? = nil,
        on navigationController: AppNavigationController? = nil
    ) {
        let targetNavigationController = navigationController ?? profileNavigationController
        let viewModel: ReportConcernViewModel
        if let planID {
            viewModel = ReportConcernViewModel(
                planID: planID,
                repository: container.discoverRepository
            )
        } else if let userBusinessID {
            viewModel = ReportConcernViewModel(
                userBusinessID: userBusinessID,
                repository: container.friendsRepository
            )
        } else {
            return
        }
        let controller = ReportConcernSheetViewController(
            viewModel: viewModel,
            onRoute: { [weak targetNavigationController] _ in
                targetNavigationController?.dismiss(animated: true)
            }
        )
        controller.modalPresentationStyle = .pageSheet
        if let sheet = controller.sheetPresentationController {
            sheet.detents = [.large()]
            sheet.prefersGrabberVisible = false
            sheet.preferredCornerRadius = 28
        }
        targetNavigationController?.showDetailViewController(controller, sender: self)
    }
}

extension MainCoordinator: CoinCoordinating {
    func handleCoinRoute(_ route: CoinRoute) {
        switch route {
        case .activity:
            let controller = CoinActivityViewController(
                viewModel: CoinActivityViewModel(repository: container.coinRepository)
            )
            profileNavigationController?.show(controller, sender: self)
        case let .packages(options):
            let controller = CoinPackageSelectionViewController(
                viewModel: CoinPackageSelectionViewModel(
                    options: options,
                    repository: container.coinRepository,
                    storeKit: container.storeKitPurchaseService,
                    refreshStore: container.coinRefreshStore
                ),
                coordinator: self
            )
            configureSheet(
                controller,
                heightRatio: 0.86,
                maximumHeight: 780,
                identifier: "coinPackages"
            )
            profileNavigationController?.showDetailViewController(controller, sender: self)
        }
    }
}

extension MainCoordinator: CoinPackageSelectionCoordinating {
    func handleCoinPackageSelectionRoute(_ route: CoinPackageSelectionRoute) {
        switch route {
        case .close, .purchased:
            profileNavigationController?.dismiss(animated: true)
        }
    }
}

extension MainCoordinator: DinnerPreferencesCoordinating {
    func handleDinnerPreferencesRoute(_ route: DinnerPreferencesRoute) {
        switch route {
        case .saved:
            profileNavigationController?.popViewController(animated: true)
        }
    }
}

extension MainCoordinator: EditProfileCoordinating {
    func handleEditProfileRoute(_ route: EditProfileRoute) {
        switch route {
        case .saved:
            profileNavigationController?.popViewController(animated: true)
        }
    }
}

extension MainCoordinator: FriendsCoordinating, FriendProfileCoordinating {
    func handleFriendsRoute(_ route: FriendsRoute) {
        switch route {
        case let .profile(businessID):
            let viewModel = FriendProfileViewModel(
                businessID: businessID,
                repository: container.friendsRepository,
                refreshStore: container.friendsRefreshStore
            )
            let controller = FriendProfileViewController(
                viewModel: viewModel,
                imageLoader: container.remoteImageLoader,
                coordinator: self
            )
            friendsNavigationController?.show(controller, sender: self)
        }
    }

    func handleFriendProfileRoute(_ route: FriendProfileRoute) {
        switch route {
        case let .more(subject):
            showUserActions(for: subject, on: friendsNavigationController)
        case let .message(subject):
            showChat(
                ChatDetailContext(subject: subject, conversationID: nil),
                on: friendsNavigationController
            )
        case let .video(subject):
            showCall(with: subject, on: friendsNavigationController)
        case .dinners, .invite, .gift:
            break
        }
    }
}

extension MainCoordinator: ChatsCoordinating {
    func handleChatsRoute(_ route: ChatsRoute) {
        switch route {
        case .newMessage:
            showNewMessageSheet()
        case let .conversation(context):
            showChat(context, on: chatsNavigationController)
        }
    }

    private func showNewMessageSheet() {
        let controller = NewMessageViewController(
            viewModel: NewMessageViewModel(repository: container.friendsRepository),
            imageLoader: container.remoteImageLoader,
            coordinator: self
        )
        controller.modalPresentationStyle = .pageSheet
        if let sheet = controller.sheetPresentationController {
            let detent = UISheetPresentationController.Detent.custom(
                identifier: .init("newMessage")
            ) { context in
                min(690, context.maximumDetentValue)
            }
            sheet.detents = [detent]
            sheet.prefersGrabberVisible = false
            sheet.preferredCornerRadius = 32
            sheet.prefersScrollingExpandsWhenScrolledToEdge = false
        }
        chatsNavigationController?.showDetailViewController(controller, sender: self)
    }
}

extension MainCoordinator: NewMessageCoordinating {
    func handleNewMessageRoute(_ route: NewMessageRoute) {
        switch route {
        case .close:
            chatsNavigationController?.dismiss(animated: true)
        case let .conversation(context):
            chatsNavigationController?.dismiss(animated: true) { [weak self] in
                guard let self = self else { return }
                self.showChat(context, on: self.chatsNavigationController)
            }
        }
    }
}

extension MainCoordinator: ChatDetailCoordinating {
    func handleChatDetailRoute(_ route: ChatDetailRoute) {
        switch route {
        case let .more(subject):
            showUserActions(for: subject, on: activeChatNavigationController)
        case let .video(subject):
            showCall(with: subject, on: activeChatNavigationController)
        case let .gift(context):
            showGiftPicker(context)
        }
    }

    private func showChat(
        _ context: ChatDetailContext,
        on navigationController: AppNavigationController?
    ) {
        let controller = ChatDetailViewController(
            viewModel: ChatDetailViewModel(
                context: context,
                repository: container.chatRepository
            ),
            imageLoader: container.remoteImageLoader,
            coordinator: self
        )
        activeChatNavigationController = navigationController
        navigationController?.show(controller, sender: self)
    }

    private func showCall(
        with subject: UserActionSubject,
        on navigationController: AppNavigationController?
    ) {
        let controller = CallViewController(
            viewModel: CallViewModel(
                subject: subject,
                repository: container.chatRepository,
                permissionAuthorizer: container.mediaPermissionAuthorizer
            ),
            imageLoader: container.remoteImageLoader,
            coordinator: self
        )
        activeCallNavigationController = navigationController
        navigationController?.showDetailViewController(controller, sender: self)
    }

    private func showGiftPicker(_ context: ChatDetailContext) {
        let controller = GiftPickerViewController(
            viewModel: GiftPickerViewModel(
                context: context,
                repository: container.giftRepository
            ),
            imageLoader: container.remoteImageLoader,
            coordinator: self
        )
        controller.modalPresentationStyle = .pageSheet
        if let sheet = controller.sheetPresentationController {
            sheet.detents = [.large()]
            sheet.prefersGrabberVisible = false
            sheet.preferredCornerRadius = 28
            sheet.prefersScrollingExpandsWhenScrolledToEdge = false
        }
        activeChatNavigationController?.showDetailViewController(controller, sender: self)
    }

    private func showGiftConfirmation(
        context: ChatDetailContext,
        gift: VirtualGift,
        balanceCoins: Int
    ) {
        let controller = GiftConfirmationViewController(
            viewModel: GiftConfirmationViewModel(
                context: context,
                gift: gift,
                balanceCoins: balanceCoins,
                repository: container.chatRepository
            ),
            imageLoader: container.remoteImageLoader,
            coordinator: self
        )
        configureContentFittingSheet(
            controller,
            on: activeChatNavigationController,
            identifier: "giftConfirmation"
        )
        activeChatNavigationController?.showDetailViewController(controller, sender: self)
    }

    private func showUserActions(
        for subject: UserActionSubject,
        on navigationController: AppNavigationController?
    ) {
        let viewModel = UserActionSheetViewModel(
            subject: subject,
            repository: container.friendsRepository
        )
        let controller = UserActionSheetViewController(
            viewModel: viewModel,
            onResult: { [weak self, weak navigationController] result in
                guard let navigationController = navigationController else { return }
                let confirmation: UserConfirmationKind?
                switch result {
                case .cancelled, .requestReport:
                    confirmation = nil
                case .requestRemoveFriend:
                    confirmation = .removeFriend(subject)
                case .requestBlock:
                    confirmation = .block(subject)
                }
                navigationController.dismiss(animated: true) { [weak self, weak navigationController] in
                    guard let self = self,
                          let navigationController = navigationController else { return }
                    if result == .requestReport {
                        self.showReportConcern(
                            userBusinessID: subject.businessID,
                            on: navigationController
                        )
                    } else if let confirmation {
                        self.showUserConfirmation(confirmation, on: navigationController)
                    }
                }
            }
        )
        controller.modalPresentationStyle = .pageSheet
        if let sheet = controller.sheetPresentationController {
            let detent = UISheetPresentationController.Detent.custom(
                identifier: .init("userActions")
            ) { [weak controller, weak navigationController] context in
                guard let controller = controller else { return context.maximumDetentValue }
                let safeAreaFrame = navigationController?.view.safeAreaLayoutGuide.layoutFrame
                let width = safeAreaFrame?.width ?? controller.view.bounds.width
                return min(
                    controller.preferredSheetHeight(fittingWidth: width),
                    context.maximumDetentValue
                )
            }
            sheet.detents = [detent]
            sheet.prefersGrabberVisible = false
            sheet.preferredCornerRadius = 28
        }
        navigationController?.showDetailViewController(controller, sender: self)
    }

    private func showUserConfirmation(
        _ kind: UserConfirmationKind,
        on navigationController: AppNavigationController?
    ) {
        let viewModel = UserConfirmationSheetViewModel(
            kind: kind,
            repository: container.friendsRepository,
            refreshStore: container.friendsRefreshStore
        )
        let controller = UserConfirmationSheetViewController(
            viewModel: viewModel,
            onResult: { [weak self, weak navigationController] result in
                guard let navigationController = navigationController else { return }
                if result == .blocked, case let .block(subject) = kind {
                    self?.container.settingsStore.saveBlockedPerson(BlockedPerson(
                        id: subject.businessID,
                        name: subject.name,
                        avatarURL: subject.avatarURL
                    ))
                }
                navigationController.dismiss(animated: true)
            }
        )
        configureContentFittingSheet(
            controller,
            on: navigationController,
            identifier: "userActionConfirmation"
        )
        navigationController?.showDetailViewController(controller, sender: self)
    }
}

extension MainCoordinator: CallCoordinating {
    func handleCallRoute(_ route: CallRoute) {
        guard let navigationController = activeCallNavigationController else { return }
        switch route {
        case .end:
            navigationController.dismiss(animated: true)
            activeCallNavigationController = nil
        }
    }
}

extension MainCoordinator: GiftPickerCoordinating {
    func handleGiftPickerRoute(_ route: GiftPickerRoute, context: ChatDetailContext) {
        switch route {
        case .close:
            activeChatNavigationController?.dismiss(animated: true)
        case let .confirm(gift, balanceCoins):
            activeChatNavigationController?.dismiss(animated: true) { [weak self] in
                guard let self = self else { return }
                self.showGiftConfirmation(
                    context: context,
                    gift: gift,
                    balanceCoins: balanceCoins
                )
            }
        }
    }
}

extension MainCoordinator: GiftConfirmationCoordinating {
    func handleGiftConfirmationRoute(
        _ route: GiftConfirmationRoute,
        context: ChatDetailContext
    ) {
        switch route {
        case .close, .sent:
            activeChatNavigationController?.dismiss(animated: true)
        case .chooseAnother:
            activeChatNavigationController?.dismiss(animated: true) { [weak self] in
                guard let self = self else { return }
                self.showGiftPicker(context)
            }
        }
    }
}

extension MainCoordinator: DiscoverCoordinating, MyDinnersCoordinating,
    PlanDetailCoordinating, CreatePlanCoordinating {
    func showCreatePlan() {
        let viewModel = CreatePlanViewModel(
            repository: container.discoverRepository,
            permissionAuthorizer: container.mediaPermissionAuthorizer,
            scheduler: container.mainScheduler
        )
        let controller = CreatePlanViewController(
            viewModel: viewModel,
            imageLoader: container.remoteImageLoader,
            coordinator: self
        )
        discoverNavigationController?.show(controller, sender: self)
    }

    func showCreatedPlan(id: UUID, accessMode: CreatePlanAccessMode) {
        switch accessMode {
        case .invitation:
            showSentInvitationDetails(id: id)
        case .public:
            showPlanDetails(id: id)
        }
    }

    func showSentInvitationDetails(id: UUID) {
        let viewModel = SentInvitationDetailViewModel(
            planID: id,
            repository: container.discoverRepository
        )
        let controller = SentInvitationDetailViewController(viewModel: viewModel)
        discoverNavigationController?.show(controller, sender: self)
    }

    func showMyDinners() {
        let viewModel = MyDinnersViewModel(repository: container.discoverRepository)
        let controller = MyDinnersViewController(
            viewModel: viewModel,
            imageLoader: container.remoteImageLoader,
            coordinator: self
        )
        discoverNavigationController?.show(controller, sender: self)
    }

    func showPlanDetails(id: UUID) {
        let viewModel = PlanDetailViewModel(
            planID: id,
            repository: container.discoverRepository
        )
        let controller = PlanDetailViewController(
            viewModel: viewModel,
            imageLoader: container.remoteImageLoader,
            coordinator: self
        )
        discoverNavigationController?.show(controller, sender: self)
    }

    func showPlanConfirmation(
        _ content: PlanDetailConfirmationContent,
        onConfirm: @escaping (PlanDetailConfirmedAction) -> Void
    ) {
        let viewModel = PlanActionSheetViewModel(content: content)
        let controller = PlanActionSheetViewController(
            viewModel: viewModel,
            onRoute: { [weak self] route in
                guard let self = self else { return }
                self.discoverNavigationController?.dismiss(animated: true) {
                    if case let .confirmed(action) = route {
                        onConfirm(action)
                    }
                }
            }
        )
        configureContentFittingSheet(
            controller,
            on: discoverNavigationController,
            identifier: "planAction"
        )
        discoverNavigationController?.showDetailViewController(controller, sender: self)
    }

    func showIcebreakers() {
        let controller = IcebreakerSheetViewController(
            viewModel: IcebreakerSheetViewModel(),
            onClose: { [weak self] in
                guard let self = self else { return }
                self.discoverNavigationController?.dismiss(animated: true)
            }
        )
        configureSheet(controller, heightRatio: 0.58, maximumHeight: 510, identifier: "icebreakers")
        discoverNavigationController?.showDetailViewController(controller, sender: self)
    }

    func showPlanReportConcern(planID: UUID) {
        showReportConcern(planID: planID, on: discoverNavigationController)
    }

    func showLocationPicker(
        locations: [DiscoverLocation],
        selectedLocation: DiscoverLocation?,
        onSelect: @escaping (DiscoverLocation) -> Void
    ) {
        let viewModel = LocationPickerViewModel(
            locations: locations,
            selectedLocation: selectedLocation
        )
        let controller = LocationPickerViewController(
            viewModel: viewModel,
            onRoute: { [weak self] route in
                guard let self = self else { return }
                switch route {
                case .cancel:
                    self.discoverNavigationController?.dismiss(animated: true)
                case let .selected(location):
                    onSelect(location)
                    self.discoverNavigationController?.dismiss(animated: true)
                }
            }
        )
        controller.modalPresentationStyle = .pageSheet
        if let sheet = controller.sheetPresentationController {
            let locationDetent = UISheetPresentationController.Detent.custom(
                identifier: .init("locationPicker")
            ) { context in
                min(context.maximumDetentValue * 0.72, 650)
            }
            sheet.detents = [locationDetent]
            sheet.prefersGrabberVisible = false
            sheet.preferredCornerRadius = 28
        }
        discoverNavigationController?.showDetailViewController(controller, sender: self)
    }

    func showFilter(
        initialFilter: DiscoverFilter,
        locations: [DiscoverLocation],
        onApply: @escaping (DiscoverFilter) -> Void
    ) {
        let viewModel = DiscoverFilterViewModel(
            initialFilter: initialFilter,
            locations: locations,
            repository: container.profileSetupRepository
        )
        let controller = DiscoverFilterViewController(
            viewModel: viewModel,
            imageLoader: container.remoteImageLoader,
            onRoute: { [weak self] route in
                guard let self = self else { return }
                switch route {
                case .cancel:
                    self.discoverNavigationController?.dismiss(animated: true)
                case let .apply(filter):
                    onApply(filter)
                    self.discoverNavigationController?.dismiss(animated: true)
                }
            }
        )
        controller.modalPresentationStyle = .pageSheet
        if let sheet = controller.sheetPresentationController {
            sheet.detents = [.large()]
            sheet.prefersGrabberVisible = false
            sheet.preferredCornerRadius = 28
        }
        discoverNavigationController?.showDetailViewController(controller, sender: self)
    }

    private func configureSheet(
        _ controller: UIViewController,
        heightRatio: CGFloat,
        maximumHeight: CGFloat,
        identifier: String
    ) {
        controller.modalPresentationStyle = .pageSheet
        guard let sheet = controller.sheetPresentationController else { return }
        let detent = UISheetPresentationController.Detent.custom(
            identifier: .init(identifier)
        ) { context in
            min(context.maximumDetentValue * heightRatio, maximumHeight)
        }
        sheet.detents = [detent]
        sheet.prefersGrabberVisible = false
        sheet.preferredCornerRadius = 28
    }

    private func configureContentFittingSheet<Controller>(
        _ controller: Controller,
        on navigationController: AppNavigationController?,
        identifier: String
    ) where Controller: UIViewController & SheetContentHeightProviding {
        controller.modalPresentationStyle = .pageSheet
        guard let sheet = controller.sheetPresentationController else { return }
        let detent = UISheetPresentationController.Detent.custom(
            identifier: .init(identifier)
        ) { [weak controller, weak navigationController] context in
            guard let controller else { return context.maximumDetentValue }
            let safeAreaWidth = navigationController?.view.safeAreaLayoutGuide.layoutFrame.width ?? 0
            let fittingWidth = safeAreaWidth > 0 ? safeAreaWidth : controller.view.bounds.width
            guard fittingWidth > 0 else { return context.maximumDetentValue }
            return min(
                controller.preferredSheetHeight(fittingWidth: fittingWidth),
                context.maximumDetentValue
            )
        }
        sheet.detents = [detent]
        sheet.prefersGrabberVisible = false
        sheet.preferredCornerRadius = 28
    }
}
