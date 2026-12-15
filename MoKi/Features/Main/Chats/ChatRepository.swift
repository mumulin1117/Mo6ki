import Foundation
import Moya
import RxMoya
import RxSwift

protocol ChatRepositoryType: AnyObject {
    var conversations: Observable<[ChatConversation]> { get }
    var events: Observable<ChatSocketEvent> { get }
    func messages(conversationID: UUID) -> Observable<[ChatMessage]>
    func start()
    func stop()
    func refreshConversations() -> Completable
    func loadMessages(conversationID: UUID) -> Completable
    func markRead(conversationID: UUID) -> Completable
    func removeConversation(conversationID: UUID)
    func sendMessage(
        clientMessageID: UUID,
        conversationID: UUID?,
        recipientBusinessID: Int?,
        body: String
    ) -> Completable
    func sendGift(
        clientMessageID: UUID,
        conversationID: UUID?,
        recipientBusinessID: Int?,
        giftID: Int
    ) -> Single<ChatSocketEvent>
}

final class ChatRepository: ChatRepositoryType {
    private let provider: MoyaProvider<ChatAPI>
    private let socket: ChatWebSocketClientType
    private let store: ChatSessionStoring
    private let disposeBag = DisposeBag()
    private var hasStarted = false

    var conversations: Observable<[ChatConversation]> { store.conversations }
    var events: Observable<ChatSocketEvent> { socket.events }

    init(
        provider: MoyaProvider<ChatAPI>,
        socket: ChatWebSocketClientType,
        store: ChatSessionStoring
    ) {
        self.provider = provider
        self.socket = socket
        self.store = store
    }

    func messages(conversationID: UUID) -> Observable<[ChatMessage]> {
        store.messages(conversationID: conversationID)
    }

    func start() {
        if !hasStarted {
            hasStarted = true
            socket.events
                .subscribe(with: self) { owner, event in
                    owner.store.apply(event)
                }
                .disposed(by: disposeBag)
        }
        socket.connect()
    }

    func stop() {
        socket.disconnect()
        store.clear()
        hasStarted = false
    }

    func refreshConversations() -> Completable {
        provider.rx.request(.conversations)
            .map([ChatConversationDTO].self)
            .do(onSuccess: { [store] values in
                store.replaceConversations(values.map {
                    ChatConversation(
                        id: $0.id,
                        businessID: $0.businessId,
                        name: $0.name,
                        lastMessage: $0.lastMessage,
                        avatarURL: $0.avatarUrl,
                        unreadCount: $0.unreadCount,
                        isFriend: $0.isFriend
                    )
                })
            })
            .asCompletable()
            .catch { .error(NetworkError.map($0)) }
    }

    func loadMessages(conversationID: UUID) -> Completable {
        provider.rx.request(.messages(
            conversationID: conversationID,
            beforeSequence: nil,
            afterSequence: nil,
            limit: 50
        ))
        .map([ChatMessageDTO].self)
        .do(onSuccess: { [store] values in
            store.mergeMessages(values.map(ChatMessage.init(dto:)), conversationID: conversationID)
        })
        .asCompletable()
        .catch { .error(NetworkError.map($0)) }
    }

    func markRead(conversationID: UUID) -> Completable {
        provider.rx.request(.markRead(conversationID: conversationID))
            .do(onSuccess: { [store] _ in store.markRead(conversationID: conversationID) })
            .asCompletable()
            .catch { .error(NetworkError.map($0)) }
    }

    func removeConversation(conversationID: UUID) {
        store.removeConversation(conversationID)
    }

    func sendMessage(
        clientMessageID: UUID,
        conversationID: UUID?,
        recipientBusinessID: Int?,
        body: String
    ) -> Completable {
        let normalizedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedBody.isEmpty else { return .empty() }
        return socket.send(ChatSocketCommand(
            type: "message.send",
            payload: .message(ChatSendMessagePayload(
                clientMessageId: clientMessageID,
                conversationId: conversationID,
                recipientBusinessId: recipientBusinessID,
                body: normalizedBody
            ))
        ))
    }

    func sendGift(
        clientMessageID: UUID,
        conversationID: UUID?,
        recipientBusinessID: Int?,
        giftID: Int
    ) -> Single<ChatSocketEvent> {
        let response = Observable.merge(
            socket.events
                .filter { $0.payload.clientMessageId == clientMessageID },
            socket.errors
                .filter { $0.clientMessageId == clientMessageID }
                .flatMap { error -> Observable<ChatSocketEvent> in
                    .error(ChatGiftSendError(code: error.code))
                }
        )
        .take(1)
        .timeout(.seconds(12), scheduler: MainScheduler.instance)
        .asSingle()
        let send = socket.send(ChatSocketCommand(
            type: "gift.send",
            payload: .gift(ChatSendGiftPayload(
                clientMessageId: clientMessageID,
                conversationId: conversationID,
                recipientBusinessId: recipientBusinessID,
                giftId: giftID
            ))
        ))
        .andThen(Single.just(()))
        return Single.zip(send, response).map(\.1)
    }
}

private struct ChatGiftSendError: LocalizedError {
    let code: String

    var errorDescription: String? {
        switch code {
        case "INSUFFICIENT_COINS":
            return "No tienes suficientes monedas para este regalo."
        case "GIFT_NOT_FOUND":
            return "Este regalo ya no está disponible."
        case "CONVERSATION_NOT_FOUND", "RECIPIENT_NOT_FOUND":
            return "Esta conversación ya no está disponible."
        default:
            return "No se pudo enviar el regalo. Inténtalo de nuevo."
        }
    }
}
