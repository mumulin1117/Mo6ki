import Foundation
import RxSwift

final class AppContainer {
    let tokenStore: AuthTokenStoring
    let sessionLifecycleStore: SessionLifecycleStoring
    let authRepository: AuthRepositoryType
    let profileSetupRepository: ProfileSetupRepositoryType
    let discoverRepository: DiscoverRepositoryType
    let friendsRepository: FriendsRepositoryType
    let chatRepository: ChatRepositoryType
    let giftRepository: GiftRepositoryType
    let coinRepository: CoinRepositoryType
    let storeKitPurchaseService: StoreKitPurchasing
    let coinRefreshStore: CoinRefreshStoring
    let friendsRefreshStore: FriendsRefreshStoring
    let discoverFilterStore: DiscoverFilterStoring
    let settingsStore: SettingsLocalStoring
    let remoteImageLoader: RemoteImageLoading
    let mediaPermissionAuthorizer: MediaPermissionAuthorizing
    let mainScheduler: any SchedulerType

    init(
        tokenStore: AuthTokenStoring = AuthTokenStore(),
        mainScheduler: any SchedulerType = MainScheduler.instance
    ) {
        self.tokenStore = tokenStore
        self.mainScheduler = mainScheduler
        let sessionLifecycleStore = SessionLifecycleStore()
        self.sessionLifecycleStore = sessionLifecycleStore
        let provider = NetworkProviderFactory.makeAuthProvider(
            tokenStore: tokenStore,
            sessionLifecycleStore: sessionLifecycleStore
        )
        let authRepository = AuthRepository(provider: provider)
        self.authRepository = authRepository
        coinRepository = CoinRepository(
            provider: NetworkProviderFactory.makeCoinProvider(
                tokenStore: tokenStore,
                sessionLifecycleStore: sessionLifecycleStore
            )
        )
        storeKitPurchaseService = StoreKitPurchaseService()
        coinRefreshStore = CoinRefreshStore()
        let profileSetupProvider = NetworkProviderFactory.makeProfileSetupProvider(
            tokenStore: tokenStore,
            sessionLifecycleStore: sessionLifecycleStore
        )
        profileSetupRepository = ProfileSetupRepository(provider: profileSetupProvider)
        discoverRepository = DiscoverRepository(
            provider: NetworkProviderFactory.makeDiscoverProvider(
                tokenStore: tokenStore,
                sessionLifecycleStore: sessionLifecycleStore
            )
        )
        friendsRepository = FriendsRepository(
            provider: NetworkProviderFactory.makeFriendsProvider(
                tokenStore: tokenStore,
                sessionLifecycleStore: sessionLifecycleStore
            )
        )
        chatRepository = ChatRepository(
            provider: NetworkProviderFactory.makeChatProvider(
                tokenStore: tokenStore,
                sessionLifecycleStore: sessionLifecycleStore
            ),
            socket: ChatWebSocketClient(tokenStore: tokenStore),
            store: ChatSessionStore(tokenStore: tokenStore)
        )
        giftRepository = GiftRepository(
            provider: NetworkProviderFactory.makeGiftProvider(
                tokenStore: tokenStore,
                sessionLifecycleStore: sessionLifecycleStore
            )
        )
        friendsRefreshStore = FriendsRefreshStore()
        discoverFilterStore = DiscoverFilterStore()
        settingsStore = SettingsLocalStore()
        mediaPermissionAuthorizer = MediaPermissionService()
        remoteImageLoader = RemoteImageLoader(
            provider: NetworkProviderFactory.makeRemoteImageProvider()
        )
    }
}
