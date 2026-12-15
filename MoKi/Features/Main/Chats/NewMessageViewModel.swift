import Foundation
import RxCocoa
import RxSwift

struct NewMessageContent: Equatable {
    let friends: [NewMessageFriend]
    let emptyMessage: String?
}

struct NewMessageFriend: Equatable {
    let businessID: Int
    let name: String
    let avatarURL: URL?
}

enum NewMessageRoute: Equatable {
    case close
    case conversation(ChatDetailContext)
}

final class NewMessageViewModel {
    struct Input {
        let load: Observable<Void>
        let searchText: Observable<String>
        let closeTapped: Observable<Void>
        let friendTapped: Observable<NewMessageFriend>
    }

    struct Output {
        let content: Driver<NewMessageContent>
        let errorMessage: Signal<String>
        let route: Signal<NewMessageRoute>
    }

    private let repository: FriendsRepositoryType
    private let friends = BehaviorRelay<[NewMessageFriend]>(value: [])
    private let disposeBag = DisposeBag()

    init(repository: FriendsRepositoryType) {
        self.repository = repository
    }

    func transform(input: Input) -> Output {
        let errorMessage = PublishRelay<String>()
        input.load
            .flatMapLatest { [repository] _ in
                repository.overview()
                    .map { overview in
                        overview.friends.map {
                            NewMessageFriend(
                                businessID: $0.businessId,
                                name: $0.name,
                                avatarURL: $0.avatarUrl
                            )
                        }
                    }
                    .map(Optional.some)
                    .catch { error in
                        errorMessage.accept(error.localizedDescription)
                        return .just(nil)
                    }
            }
            .compactMap { $0 }
            .bind(to: friends)
            .disposed(by: disposeBag)

        let normalizedSearch = input.searchText
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .distinctUntilChanged()
            .startWith("")
        let content = Observable.combineLatest(friends, normalizedSearch)
            .map { friends, query in
                let visibleFriends = query.isEmpty
                    ? friends
                    : friends.filter { friend in
                        friend.name.range(
                            of: query,
                            options: [.caseInsensitive, .diacriticInsensitive],
                            locale: .current
                        ) != nil
                    }
                return NewMessageContent(
                    friends: visibleFriends,
                    emptyMessage: visibleFriends.isEmpty ? "Ninguna amistad coincide con este nombre." : nil
                )
            }
            .asDriver(
                onErrorJustReturn: NewMessageContent(
                    friends: [],
                    emptyMessage: "Ninguna amistad coincide con este nombre."
                )
            )

        let selectedFriend = input.friendTapped.map { friend in
            NewMessageRoute.conversation(ChatDetailContext(
                subject: UserActionSubject(
                    businessID: friend.businessID,
                    name: friend.name,
                    avatarURL: friend.avatarURL,
                    isFriend: true
                ),
                conversationID: nil
            ))
        }

        return Output(
            content: content,
            errorMessage: errorMessage.asSignal(),
            route: Observable.merge(
                input.closeTapped.map { NewMessageRoute.close },
                selectedFriend
            )
            .asSignal(onErrorSignalWith: .empty())
        )
    }
}
