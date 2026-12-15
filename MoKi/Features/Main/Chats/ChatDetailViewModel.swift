import Foundation
import RxCocoa
import RxSwift

struct ChatDetailContext: Equatable {
    let subject: UserActionSubject
    let conversationID: UUID?
}

enum ChatDetailRoute: Equatable {
    case more(UserActionSubject)
    case video(UserActionSubject)
    case gift(ChatDetailContext)
}

struct ChatDetailMessageItem: Equatable {
    enum Kind: Equatable {
        case text
        case videoCallRequest
    }

    let id: UUID
    let text: String
    let gift: ChatGift?
    let isOutgoing: Bool
    let kind: Kind
}

final class ChatDetailViewModel {
    struct Input {
        let load: Observable<Void>
        let messageText: Observable<String>
        let sendTapped: Observable<Void>
        let videoTapped: Observable<Void>
        let giftTapped: Observable<Void>
        let moreTapped: Observable<Void>
    }

    struct Output {
        let subject: Driver<UserActionSubject>
        let messages: Driver<[ChatDetailMessageItem]>
        let isSendEnabled: Driver<Bool>
        let clearMessage: Signal<Void>
        let errorMessage: Signal<String>
        let route: Signal<ChatDetailRoute>
    }

    private let context: ChatDetailContext
    private let repository: ChatRepositoryType
    private let disposeBag = DisposeBag()

    init(context: ChatDetailContext, repository: ChatRepositoryType) {
        self.context = context
        self.repository = repository
    }

    func transform(input: Input) -> Output {
        let conversationID = BehaviorRelay<UUID?>(value: context.conversationID)
        let pendingMessageIDs = BehaviorRelay<Set<UUID>>(value: [])
        let clearMessage = PublishRelay<Void>()
        let errorMessage = PublishRelay<String>()

        repository.start()

        let resolvedConversationID = input.load
            .flatMapLatest { [repository, context] _ in
                if let conversationID = context.conversationID {
                    return Observable.just(Optional.some(conversationID))
                }
                return repository.refreshConversations()
                    .andThen(repository.conversations.take(1))
                    .catch { error in
                        errorMessage.accept(error.localizedDescription)
                        return repository.conversations.take(1)
                    }
                    .map { conversations in
                        conversations.first(where: {
                            $0.businessID == context.subject.businessID
                        })?.id
                    }
            }

        resolvedConversationID
            .do(onNext: { resolvedID in conversationID.accept(resolvedID) })
            .compactMap { $0 }
            .flatMapLatest { [repository] conversationID in
                repository.loadMessages(conversationID: conversationID)
                    .andThen(repository.markRead(conversationID: conversationID))
                    .andThen(Observable.just(()))
                    .catch { error in
                        errorMessage.accept(error.localizedDescription)
                        return .empty()
                    }
            }
            .subscribe()
            .disposed(by: disposeBag)

        repository.events
            .filter { [context] event in
                event.conversationId == conversationID.value &&
                    event.payload.senderBusinessId == context.subject.businessID
            }
            .flatMapLatest { [repository] event in
                repository.markRead(conversationID: event.conversationId)
                    .andThen(Observable.just(()))
                    .catch { _ in .empty() }
            }
            .subscribe()
            .disposed(by: disposeBag)

        repository.events
            .filter { event in
                pendingMessageIDs.value.contains(event.payload.clientMessageId)
            }
            .subscribe(with: self) { owner, event in
                var pending = pendingMessageIDs.value
                pending.remove(event.payload.clientMessageId)
                pendingMessageIDs.accept(pending)
                conversationID.accept(event.conversationId)
                guard owner.context.conversationID == nil else { return }
                owner.repository.refreshConversations()
                    .subscribe()
                    .disposed(by: owner.disposeBag)
            }
            .disposed(by: disposeBag)

        let normalizedMessage = input.messageText
            .map(Self.normalize)
            .distinctUntilChanged()
            .share(replay: 1, scope: .whileConnected)

        input.sendTapped
            .withLatestFrom(normalizedMessage)
            .filter { !$0.isEmpty }
            .flatMapLatest { [repository, context] body -> Observable<Void> in
                let clientMessageID = UUID()
                var pending = pendingMessageIDs.value
                pending.insert(clientMessageID)
                pendingMessageIDs.accept(pending)
                return repository.sendMessage(
                    clientMessageID: clientMessageID,
                    conversationID: conversationID.value,
                    recipientBusinessID: conversationID.value == nil
                        ? context.subject.businessID
                        : nil,
                    body: body
                )
                .andThen(Observable.just(()))
                .do(onNext: { clearMessage.accept(()) })
                .catch { error in
                    var pending = pendingMessageIDs.value
                    pending.remove(clientMessageID)
                    pendingMessageIDs.accept(pending)
                    errorMessage.accept(error.localizedDescription)
                    return .empty()
                }
            }
            .subscribe()
            .disposed(by: disposeBag)

        let messages = conversationID
            .compactMap { $0 }
            .distinctUntilChanged()
            .flatMapLatest { [repository] in repository.messages(conversationID: $0) }
            .map { [context] messages in
                messages.map { message in
                    ChatDetailMessageItem(
                        id: message.id ?? message.clientMessageID,
                        text: message.body,
                        gift: message.gift,
                        isOutgoing: message.senderBusinessID != context.subject.businessID,
                        kind: message.body == ChatMessageContent.videoCallRequestBody
                            ? .videoCallRequest
                            : .text
                    )
                }
            }
            .startWith([])
            .asDriver(onErrorJustReturn: [])

        return Output(
            subject: .just(context.subject),
            messages: messages,
            isSendEnabled: normalizedMessage
                .map { !$0.isEmpty }
                .asDriver(onErrorJustReturn: false),
            clearMessage: clearMessage.asSignal(),
            errorMessage: errorMessage.asSignal(),
            route: Observable.merge(
                input.moreTapped.map { [context] in ChatDetailRoute.more(context.subject) },
                input.videoTapped.map { [context] in ChatDetailRoute.video(context.subject) },
                input.giftTapped.map { [context] in ChatDetailRoute.gift(context) }
            )
                .asSignal(onErrorSignalWith: .empty())
        )
    }

    private static func normalize(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
