import Foundation
import Moya

protocol AuthorizableTarget {
    var requiresAuthorization: Bool { get }
}

enum NetworkProviderFactory {
    static func makeAuthProvider(
        tokenStore: AuthTokenStoring,
        sessionLifecycleStore: SessionLifecycleStoring,
        stubClosure: @escaping MoyaProvider<AuthAPI>.StubClosure = { _ in .never }
    ) -> MoyaProvider<AuthAPI> {
        MoyaProvider<AuthAPI>(
            stubClosure: stubClosure,
            plugins: makePlugins(
                tokenStore: tokenStore,
                sessionLifecycleStore: sessionLifecycleStore
            )
        )
    }

    static func makeProfileSetupProvider(
        tokenStore: AuthTokenStoring,
        sessionLifecycleStore: SessionLifecycleStoring,
        stubClosure: @escaping MoyaProvider<ProfileSetupAPI>.StubClosure = { _ in .never }
    ) -> MoyaProvider<ProfileSetupAPI> {
        MoyaProvider<ProfileSetupAPI>(
            stubClosure: stubClosure,
            plugins: makePlugins(tokenStore: tokenStore, sessionLifecycleStore: sessionLifecycleStore)
        )
    }

    static func makeDiscoverProvider(
        tokenStore: AuthTokenStoring,
        sessionLifecycleStore: SessionLifecycleStoring,
        stubClosure: @escaping MoyaProvider<DiscoverAPI>.StubClosure = { _ in .never }
    ) -> MoyaProvider<DiscoverAPI> {
        MoyaProvider<DiscoverAPI>(
            stubClosure: stubClosure,
            plugins: makePlugins(tokenStore: tokenStore, sessionLifecycleStore: sessionLifecycleStore)
        )
    }

    static func makeFriendsProvider(
        tokenStore: AuthTokenStoring,
        sessionLifecycleStore: SessionLifecycleStoring,
        stubClosure: @escaping MoyaProvider<FriendsAPI>.StubClosure = { _ in .never }
    ) -> MoyaProvider<FriendsAPI> {
        MoyaProvider<FriendsAPI>(
            stubClosure: stubClosure,
            plugins: makePlugins(tokenStore: tokenStore, sessionLifecycleStore: sessionLifecycleStore)
        )
    }

    static func makeChatProvider(
        tokenStore: AuthTokenStoring,
        sessionLifecycleStore: SessionLifecycleStoring,
        stubClosure: @escaping MoyaProvider<ChatAPI>.StubClosure = { _ in .never }
    ) -> MoyaProvider<ChatAPI> {
        MoyaProvider<ChatAPI>(
            stubClosure: stubClosure,
            plugins: makePlugins(tokenStore: tokenStore, sessionLifecycleStore: sessionLifecycleStore)
        )
    }

    static func makeGiftProvider(
        tokenStore: AuthTokenStoring,
        sessionLifecycleStore: SessionLifecycleStoring,
        stubClosure: @escaping MoyaProvider<GiftAPI>.StubClosure = { _ in .never }
    ) -> MoyaProvider<GiftAPI> {
        MoyaProvider<GiftAPI>(
            stubClosure: stubClosure,
            plugins: makePlugins(tokenStore: tokenStore, sessionLifecycleStore: sessionLifecycleStore)
        )
    }

    static func makeCoinProvider(
        tokenStore: AuthTokenStoring,
        sessionLifecycleStore: SessionLifecycleStoring,
        stubClosure: @escaping MoyaProvider<CoinAPI>.StubClosure = { _ in .never }
    ) -> MoyaProvider<CoinAPI> {
        MoyaProvider<CoinAPI>(
            stubClosure: stubClosure,
            plugins: makePlugins(tokenStore: tokenStore, sessionLifecycleStore: sessionLifecycleStore)
        )
    }

    static func makeRemoteImageProvider() -> MoyaProvider<RemoteImageAPI> {
        MoyaProvider<RemoteImageAPI>()
    }

    private static func makePlugins(
        tokenStore: AuthTokenStoring,
        sessionLifecycleStore: SessionLifecycleStoring
    ) -> [PluginType] {
        var plugins: [PluginType] = [
            AcceptLanguagePlugin(),
            AuthBearerTokenPlugin(tokenStore: tokenStore),
            UnauthorizedSessionPlugin(
                tokenStore: tokenStore,
                sessionLifecycleStore: sessionLifecycleStore
            )
        ]
#if DEBUG
        plugins.append(AppNetworkLoggerPlugin())
#endif
        return plugins
    }
}

private struct UnauthorizedSessionPlugin: PluginType {
    let tokenStore: AuthTokenStoring
    let sessionLifecycleStore: SessionLifecycleStoring

    func didReceive(_ result: Result<Response, MoyaError>, target: TargetType) {
        guard let authorizableTarget = target as? AuthorizableTarget,
              authorizableTarget.requiresAuthorization,
              case let .success(response) = result,
              response.statusCode == 401,
              tokenStore.isAuthenticated
        else { return }
        tokenStore.clear()
        sessionLifecycleStore.invalidate()
    }
}

private struct AcceptLanguagePlugin: PluginType {
    func prepare(_ request: URLRequest, target: TargetType) -> URLRequest {
        var localizedRequest = request
        localizedRequest.setValue("es-MX, es;q=0.9", forHTTPHeaderField: "Accept-Language")
        return localizedRequest
    }
}

private struct AuthBearerTokenPlugin: PluginType {
    let tokenStore: AuthTokenProviding

    func prepare(_ request: URLRequest, target: TargetType) -> URLRequest {
        guard
            let authorizableTarget = target as? AuthorizableTarget,
            authorizableTarget.requiresAuthorization,
            let token = tokenStore.token
        else {
            return request
        }

        var authorizedRequest = request
        authorizedRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return authorizedRequest
    }
}
