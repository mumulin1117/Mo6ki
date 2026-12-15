import Foundation
import RxCocoa
import RxSwift

enum UserConfirmationKind: Equatable {
    case removeFriend(UserActionSubject)
    case block(UserActionSubject)

    var subject: UserActionSubject {
        switch self {
        case let .removeFriend(subject), let .block(subject):
            return subject
        }
    }
}

enum UserConfirmationResult: Equatable {
    case cancelled
    case removedFriend
    case blocked
}

final class UserConfirmationSheetViewModel {
    struct Input {
        let closeTapped: Observable<Void>
        let cancelTapped: Observable<Void>
        let confirmTapped: Observable<Void>
    }

    struct Output {
        let kind: Driver<UserConfirmationKind>
        let isLoading: Driver<Bool>
        let errorMessage: Signal<String>
        let result: Signal<UserConfirmationResult>
    }

    private let kind: UserConfirmationKind
    private let repository: FriendsRepositoryType
    private let refreshStore: FriendsRefreshStoring

    init(
        kind: UserConfirmationKind,
        repository: FriendsRepositoryType,
        refreshStore: FriendsRefreshStoring
    ) {
        self.kind = kind
        self.repository = repository
        self.refreshStore = refreshStore
    }

    func transform(input: Input) -> Output {
        let loadingRelay = BehaviorRelay(value: false)
        let errorRelay = PublishRelay<String>()
        let confirmed = input.confirmTapped
            .withLatestFrom(loadingRelay.asObservable())
            .filter { !$0 }
            .flatMapLatest {
                [kind, repository, refreshStore] _ -> Observable<UserConfirmationResult> in
                let operation: Completable
                let result: UserConfirmationResult
                switch kind {
                case let .removeFriend(subject):
                    operation = repository.removeFriend(businessID: subject.businessID)
                    result = .removedFriend
                case let .block(subject):
                    operation = repository.blockUser(businessID: subject.businessID)
                    result = .blocked
                }
                return operation
                    .andThen(Observable.just(result))
                    .do(onNext: { result in
                        if result == .removedFriend || result == .blocked {
                            refreshStore.requestRefresh()
                        }
                    })
                    .do(
                        onSubscribe: { loadingRelay.accept(true) },
                        onDispose: { loadingRelay.accept(false) }
                    )
                    .catch { error in
                        errorRelay.accept(error.localizedDescription)
                        return .empty()
                    }
            }
        let cancelled = Observable.merge(input.closeTapped, input.cancelTapped)
            .map { UserConfirmationResult.cancelled }
        return Output(
            kind: .just(kind),
            isLoading: loadingRelay.asDriver(),
            errorMessage: errorRelay.asSignal(),
            result: Observable.merge(cancelled, confirmed).asSignal(onErrorSignalWith: .empty())
        )
    }
}
