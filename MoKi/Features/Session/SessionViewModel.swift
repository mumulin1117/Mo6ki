import Foundation
import RxCocoa
import RxSwift

enum SessionRoute { case loggedOut }

final class SessionViewModel {
    struct Input { let logoutTapped: Observable<Void> }

    struct Output {
        let isLoading: Driver<Bool>
        let errorMessage: Signal<String>
        let route: Signal<SessionRoute>
    }

    private let repository: AuthRepositoryType
    private let tokenStore: AuthTokenStoring
    private let loading = BehaviorRelay(value: false)
    private let error = PublishRelay<String>()
    private let route = PublishRelay<SessionRoute>()
    private let disposeBag = DisposeBag()

    init(repository: AuthRepositoryType, tokenStore: AuthTokenStoring) {
        self.repository = repository
        self.tokenStore = tokenStore
    }

    func transform(input: Input) -> Output {
        input.logoutTapped
            .withLatestFrom(loading.asObservable())
            .filter { !$0 }
            .flatMapLatest { [repository, tokenStore, loading, error] _ -> Observable<Void> in
                guard tokenStore.isAuthenticated else { return .just(()) }
                return repository.logout()
                    .andThen(Observable.just(()))
                    .do(onSubscribe: { loading.accept(true) }, onDispose: { loading.accept(false) })
                    .catch { _ in
                        .just(())
                    }
            }
            .do(onNext: { [tokenStore] in tokenStore.clear() })
            .map { SessionRoute.loggedOut }
            .bind(to: route)
            .disposed(by: disposeBag)

        return Output(
            isLoading: loading.asDriver(),
            errorMessage: error.asSignal(),
            route: route.asSignal()
        )
    }
}
