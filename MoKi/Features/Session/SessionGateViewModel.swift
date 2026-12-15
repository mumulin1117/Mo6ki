import Foundation
import RxCocoa
import RxSwift

enum SessionGateRoute {
    case authenticated
    case profileSetup
    case signedOut
}

final class SessionGateViewModel {
    struct Input {
        let load: Observable<Void>
        let retryTapped: Observable<Void>
    }

    struct Output {
        let isLoading: Driver<Bool>
        let canRetry: Driver<Bool>
        let errorMessage: Signal<String>
        let route: Signal<SessionGateRoute>
    }

    private let repository: AuthRepositoryType
    private let tokenStore: AuthTokenStoring
    private let loading = BehaviorRelay(value: false)
    private let failed = BehaviorRelay(value: false)
    private let error = PublishRelay<String>()
    private let route = PublishRelay<SessionGateRoute>()
    private let disposeBag = DisposeBag()

    init(repository: AuthRepositoryType, tokenStore: AuthTokenStoring) {
        self.repository = repository
        self.tokenStore = tokenStore
    }

    func transform(input: Input) -> Output {
        Observable.merge(input.load, input.retryTapped)
            .withLatestFrom(loading.asObservable())
            .filter { !$0 }
            .flatMapLatest { [repository, loading, failed, error, tokenStore, route] _ in
                repository.currentUser()
                    .do(
                        onSubscribe: {
                            failed.accept(false)
                            loading.accept(true)
                        },
                        onDispose: { loading.accept(false) }
                    )
                    .asObservable()
                    .catch { requestError in
                        if let networkError = requestError as? NetworkError,
                           case let .server(statusCode, _) = networkError,
                           statusCode == 401 {
                            tokenStore.clear()
                            route.accept(.signedOut)
                        } else {
                            failed.accept(true)
                            error.accept(requestError.localizedDescription)
                        }
                        return .empty()
                    }
            }
            .map { user in
                user.profileCompleted
                    ? SessionGateRoute.authenticated
                    : SessionGateRoute.profileSetup
            }
            .bind(to: route)
            .disposed(by: disposeBag)

        return Output(
            isLoading: loading.asDriver(),
            canRetry: failed.asDriver(),
            errorMessage: error.asSignal(),
            route: route.asSignal()
        )
    }
}
