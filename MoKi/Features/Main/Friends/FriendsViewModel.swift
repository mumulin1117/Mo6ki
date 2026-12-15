import Foundation
import RxCocoa
import RxSwift

struct FriendsSectionContent {
    let people: [FriendPerson]
    let emptyMessage: String?
}

enum FriendsRoute: Equatable {
    case profile(Int)
}

final class FriendsViewModel {
    struct Input {
        let load: Observable<Void>
        let searchText: Observable<String>
        let acceptRequestTapped: Observable<Int>
        let dismissRequestTapped: Observable<Int>
        let profileTapped: Observable<Int>
    }

    struct Output {
        let summary: Driver<String>
        let friends: Driver<FriendsSectionContent>
        let recentTablemates: Driver<FriendsSectionContent>
        let incomingRequests: Driver<[IncomingFriendRequest]>
        let isLoading: Driver<Bool>
        let isRequestActionLoading: Driver<Bool>
        let errorMessage: Signal<String>
        let route: Signal<FriendsRoute>
    }

    private enum RequestAction {
        case accept(Int)
        case dismiss(Int)
    }

    private let repository: FriendsRepositoryType
    private let refreshStore: FriendsRefreshStoring
    private let overview = BehaviorRelay(
        value: FriendsOverview(
            friends: [],
            recentTablemates: [],
            incomingRequests: []
        )
    )
    private let loading = BehaviorRelay(value: false)
    private let requestActionLoading = BehaviorRelay(value: false)
    private let error = PublishRelay<String>()
    private let refresh = PublishRelay<Void>()
    private let disposeBag = DisposeBag()

    init(repository: FriendsRepositoryType, refreshStore: FriendsRefreshStoring) {
        self.repository = repository
        self.refreshStore = refreshStore
    }

    func transform(input: Input) -> Output {
        refresh
            .withLatestFrom(loading.asObservable())
            .filter { !$0 }
            .flatMapLatest { [repository, loading, error] _ in
                repository.overview()
                    .do(
                        onSubscribe: { loading.accept(true) },
                        onDispose: { loading.accept(false) }
                    )
                    .map(Optional.some)
                    .catch { requestError in
                        error.accept(requestError.localizedDescription)
                        return .just(nil)
                    }
            }
            .compactMap { $0 }
            .bind(to: overview)
            .disposed(by: disposeBag)

        let acceptAction = input.acceptRequestTapped
            .map(RequestAction.accept)
        let dismissAction = input.dismissRequestTapped
            .map(RequestAction.dismiss)

        Observable.merge(acceptAction, dismissAction)
            .withLatestFrom(requestActionLoading.asObservable()) { ($0, $1) }
            .filter { !$0.1 }
            .map(\.0)
            .flatMapLatest { [repository, requestActionLoading, error] action in
                let operation: Completable
                switch action {
                case let .accept(businessID):
                    operation = repository.acceptRequest(from: businessID)
                case let .dismiss(businessID):
                    operation = repository.dismissRequest(from: businessID)
                }
                return operation
                    .andThen(Single.just(true))
                    .do(
                        onSubscribe: { requestActionLoading.accept(true) },
                        onDispose: { requestActionLoading.accept(false) }
                    )
                    .catch { requestError in
                        error.accept(requestError.localizedDescription)
                        return .just(false)
                    }
            }
            .filter { $0 }
            .map { _ in () }
            .bind(to: refresh)
            .disposed(by: disposeBag)

        Observable.merge(input.load, refreshStore.refreshRequested)
            .bind(to: refresh)
            .disposed(by: disposeBag)

        let normalizedSearch = input.searchText
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .distinctUntilChanged()
            .startWith("")
            .share(replay: 1, scope: .whileConnected)

        let visibleState = Observable.combineLatest(
            overview.asObservable(),
            normalizedSearch
        )
        .share(replay: 1, scope: .whileConnected)

        let friends = visibleState
            .map { overview, query -> FriendsSectionContent in
                let people = Self.filter(overview.friends, using: query)
                let message: String?
                if people.isEmpty {
                    message = query.isEmpty
                        ? "Tu próxima amistad podría empezar en una cena."
                        : "Ninguna amistad coincide con este nombre."
                } else {
                    message = nil
                }
                return FriendsSectionContent(people: people, emptyMessage: message)
            }

        let tablemates = visibleState
            .map { overview, query -> FriendsSectionContent in
                let people = Self.filter(overview.recentTablemates, using: query)
                let message = people.isEmpty ? "Ningún compañero de mesa coincide con este nombre." : nil
                return FriendsSectionContent(people: people, emptyMessage: message)
            }

        return Output(
            summary: overview
                .map { "\($0.friends.count) amistades · Más veladas juntos" }
                .asDriver(onErrorJustReturn: "0 amistades · Más veladas juntos"),
            friends: friends.asDriver(
                onErrorJustReturn: FriendsSectionContent(people: [], emptyMessage: nil)
            ),
            recentTablemates: tablemates.asDriver(
                onErrorJustReturn: FriendsSectionContent(people: [], emptyMessage: nil)
            ),
            incomingRequests: overview
                .map(\.incomingRequests)
                .asDriver(onErrorJustReturn: []),
            isLoading: loading.asDriver(),
            isRequestActionLoading: requestActionLoading.asDriver(),
            errorMessage: error.asSignal(),
            route: input.profileTapped
                .map(FriendsRoute.profile)
                .asSignal(onErrorSignalWith: .empty())
        )
    }

    private static func filter(_ people: [FriendPerson], using query: String) -> [FriendPerson] {
        guard !query.isEmpty else { return people }
        return people.filter {
            $0.name.localizedCaseInsensitiveContains(query)
        }
    }
}
