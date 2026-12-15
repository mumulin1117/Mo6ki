import Foundation
import RxCocoa
import RxSwift

struct ChatConversation: Codable, Equatable {
    let id: UUID
    let businessID: Int
    let name: String
    let lastMessage: String
    let avatarURL: URL?
    let unreadCount: Int
    let isFriend: Bool
}

enum ChatsRoute: Equatable {
    case newMessage
    case conversation(ChatDetailContext)
}

struct ChatsContent: Equatable {
    let conversations: [ChatConversation]
    let emptyState: AppEmptyStateKind?
}

final class ChatsViewModel {
    struct Input {
        let load: Observable<Void>
        let searchText: Observable<String>
        let newMessageTapped: Observable<Void>
        let conversationTapped: Observable<ChatConversation>
        let deleteConversationTapped: Observable<ChatConversation>
    }

    struct Output {
        let content: Driver<ChatsContent>
        let errorMessage: Signal<String>
        let route: Signal<ChatsRoute>
    }

    private let repository: ChatRepositoryType
    private let disposeBag = DisposeBag()

    init(repository: ChatRepositoryType) {
        self.repository = repository
    }

    func transform(input: Input) -> Output {
        let errorRelay = PublishRelay<String>()
        repository.start()
        input.deleteConversationTapped
            .subscribe(with: self) { owner, conversation in
                owner.repository.removeConversation(conversationID: conversation.id)
            }
            .disposed(by: disposeBag)
        input.load
            .flatMapLatest { [repository] _ in
                repository.refreshConversations()
                    .andThen(Observable.just(()))
                    .catch { error in
                        errorRelay.accept(error.localizedDescription)
                        return .empty()
                    }
            }
            .subscribe()
            .disposed(by: disposeBag)

        let normalizedSearch = input.searchText
            .map(Self.normalize)
            .distinctUntilChanged()
            .startWith("")
        let content = Observable.combineLatest(
            repository.conversations,
            normalizedSearch
        )
            .map { conversations, query in
                let visibleConversations: [ChatConversation]
                if query.isEmpty {
                    visibleConversations = conversations
                } else {
                    visibleConversations = conversations.filter { conversation in
                        conversation.name.range(
                            of: query,
                            options: [.caseInsensitive, .diacriticInsensitive],
                            locale: .current
                        ) != nil
                    }
                }

                let emptyState: AppEmptyStateKind?
                if visibleConversations.isEmpty {
                    emptyState = query.isEmpty ? .chats : .filteredChats
                } else {
                    emptyState = nil
                }
                return ChatsContent(
                    conversations: visibleConversations,
                    emptyState: emptyState
                )
            }
            .asDriver(onErrorJustReturn: ChatsContent(conversations: [], emptyState: .chats))

        let newMessageRoute = input.newMessageTapped.map { ChatsRoute.newMessage }
        let conversationRoute = input.conversationTapped.map { conversation in
            ChatsRoute.conversation(ChatDetailContext(
                subject: UserActionSubject(
                    businessID: conversation.businessID,
                    name: conversation.name,
                    avatarURL: conversation.avatarURL,
                    isFriend: conversation.isFriend
                ),
                conversationID: conversation.id
            ))
        }
        return Output(
            content: content,
            errorMessage: errorRelay.asSignal(),
            route: Observable.merge(newMessageRoute, conversationRoute)
                .asSignal(onErrorSignalWith: .empty())
        )
    }

    private static func normalize(_ query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
