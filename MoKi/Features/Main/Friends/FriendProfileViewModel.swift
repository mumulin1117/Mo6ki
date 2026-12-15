import Foundation
import RxCocoa
import RxSwift

enum FriendProfileRoute: Equatable {
    case more(UserActionSubject)
    case dinners(Int)
    case invite(Int)
    case message(UserActionSubject)
    case video(UserActionSubject)
    case gift(Int)
}

final class FriendProfileViewModel {
    enum Action: Equatable {
        case more
        case dinners
        case invite
        case message
        case video
        case gift
    }

    struct Input {
        let load: Observable<Void>
        let addFriendTapped: Observable<Void>
        let actionTapped: Observable<Action>
    }

    struct Output {
        let profile: Driver<FriendProfileDetails?>
        let isLoading: Driver<Bool>
        let isActionLoading: Driver<Bool>
        let errorMessage: Signal<String>
        let route: Signal<FriendProfileRoute>
    }

    private let businessID: Int
    private let repository: FriendsRepositoryType
    private let refreshStore: FriendsRefreshStoring
    private let profileRelay = BehaviorRelay<FriendProfileDetails?>(value: nil)
    private let loadingRelay = BehaviorRelay(value: false)
    private let actionLoadingRelay = BehaviorRelay(value: false)
    private let errorRelay = PublishRelay<String>()
    private let refreshRelay = PublishRelay<Void>()
    private let disposeBag = DisposeBag()

    init(
        businessID: Int,
        repository: FriendsRepositoryType,
        refreshStore: FriendsRefreshStoring
    ) {
        self.businessID = businessID
        self.repository = repository
        self.refreshStore = refreshStore
    }

    func transform(input: Input) -> Output {
        Observable.merge(
            input.load,
            refreshRelay.asObservable(),
            refreshStore.refreshRequested
        )
            .withLatestFrom(loadingRelay.asObservable()) { ($0, $1) }
            .filter { !$0.1 }
            .flatMapLatest { [repository, businessID, loadingRelay, errorRelay] _ in
                repository.profile(businessID: businessID)
                    .map(Optional.some)
                    .do(
                        onSubscribe: { loadingRelay.accept(true) },
                        onDispose: { loadingRelay.accept(false) }
                    )
                    .catch { error in
                        errorRelay.accept(error.localizedDescription)
                        return .just(nil)
                    }
            }
            .compactMap { $0 }
            .bind(to: profileRelay)
            .disposed(by: disposeBag)

        input.addFriendTapped
            .withLatestFrom(
                Observable.combineLatest(
                    actionLoadingRelay.asObservable(),
                    profileRelay.compactMap { $0 }
                )
            )
            .filter { !$0.0 }
            .flatMapLatest {
                [repository, businessID, actionLoadingRelay, errorRelay] _, profile in
                let operation = profile.relationship == .outgoingRequest
                    ? repository.cancelRequest(to: businessID)
                    : repository.sendRequest(to: businessID)
                return operation
                    .andThen(Single.just(true))
                    .do(
                        onSubscribe: { actionLoadingRelay.accept(true) },
                        onDispose: { actionLoadingRelay.accept(false) }
                    )
                    .catch { error in
                        errorRelay.accept(error.localizedDescription)
                        return .just(false)
                    }
            }
            .filter { $0 }
            .map { _ in () }
            .bind(to: refreshRelay)
            .disposed(by: disposeBag)

        let profileRoute = input.actionTapped
            .filter { $0 == .more || $0 == .message || $0 == .video }
            .withLatestFrom(profileRelay.compactMap { $0 }) { ($0, $1) }
            .map { action, profile -> FriendProfileRoute in
                let subject = UserActionSubject(
                    businessID: profile.businessId,
                    name: profile.name,
                    avatarURL: profile.avatarUrl,
                    isFriend: profile.relationship == .friend
                )
                switch action {
                case .more: return .more(subject)
                case .message: return .message(subject)
                case .video: return .video(subject)
                case .dinners, .invite, .gift: return .dinners(profile.businessId)
                }
            }
        let otherRoute = input.actionTapped
            .filter { $0 != .more && $0 != .message && $0 != .video }
            .map { [businessID] action -> FriendProfileRoute in
                switch action {
                case .more: return .dinners(businessID)
                case .dinners: return .dinners(businessID)
                case .invite: return .invite(businessID)
                case .message: return .dinners(businessID)
                case .video: return .dinners(businessID)
                case .gift: return .gift(businessID)
                }
            }
        let route = Observable.merge(profileRoute, otherRoute)
            .asSignal(onErrorSignalWith: .empty())

        return Output(
            profile: profileRelay.asDriver(),
            isLoading: loadingRelay.asDriver(),
            isActionLoading: actionLoadingRelay.asDriver(),
            errorMessage: errorRelay.asSignal(),
            route: route
        )
    }
}
