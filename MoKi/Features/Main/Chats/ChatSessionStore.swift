import CryptoKit
import Foundation
import RxRelay
import RxSwift

protocol ChatSessionStoring: AnyObject {
    var conversations: Observable<[ChatConversation]> { get }
    func messages(conversationID: UUID) -> Observable<[ChatMessage]>
    func replaceConversations(_ conversations: [ChatConversation])
    func mergeMessages(_ messages: [ChatMessage], conversationID: UUID)
    func apply(_ event: ChatSocketEvent)
    func markRead(conversationID: UUID)
    func removeConversation(_ conversationID: UUID)
    func clear()
}

final class ChatSessionStore: ChatSessionStoring {
    private struct MessageBucket: Codable {
        let conversationID: UUID
        let messages: [ChatMessage]
    }

    private struct Cache: Codable {
        let conversations: [ChatConversation]
        let messageBuckets: [MessageBucket]
        let hiddenConversationIDs: Set<UUID>
    }

    private static let cacheKeyPrefix = "moki.chatSessionCache."
    private static let messageLimit = 200

    private let tokenStore: AuthTokenProviding
    private let defaults: UserDefaults
    private let encoder = PropertyListEncoder()
    private let decoder = PropertyListDecoder()
    private let conversationsRelay = BehaviorRelay<[ChatConversation]>(value: [])
    private let messagesRelay = BehaviorRelay<[UUID: [ChatMessage]]>(value: [:])
    private let lock = NSRecursiveLock()
    private var activeCacheKey: String?
    private var allConversations: [ChatConversation] = []
    private var hiddenConversationIDs: Set<UUID> = []

    init(
        tokenStore: AuthTokenProviding,
        defaults: UserDefaults = .standard
    ) {
        self.tokenStore = tokenStore
        self.defaults = defaults
        switchCacheIfNeeded()
    }

    var conversations: Observable<[ChatConversation]> {
        switchCacheIfNeeded()
        return conversationsRelay.asObservable()
    }

    func messages(conversationID: UUID) -> Observable<[ChatMessage]> {
        switchCacheIfNeeded()
        return messagesRelay
            .map { $0[conversationID] ?? [] }
            .distinctUntilChanged()
    }

    func replaceConversations(_ conversations: [ChatConversation]) {
        lock.lock()
        defer { lock.unlock() }
        switchCacheIfNeeded()
        allConversations = conversations
        publishConversations()
        persist()
    }

    func mergeMessages(_ messages: [ChatMessage], conversationID: UUID) {
        lock.lock()
        defer { lock.unlock() }
        switchCacheIfNeeded()
        var allMessages = messagesRelay.value
        var merged = allMessages[conversationID] ?? []
        for message in messages {
            if let index = merged.firstIndex(where: {
                $0.clientMessageID == message.clientMessageID ||
                    ($0.id != nil && $0.id == message.id)
            }) {
                merged[index] = message
            } else {
                merged.append(message)
            }
        }
        merged.sort {
            ($0.sequence ?? Int64.max, $0.createdAt) <
                ($1.sequence ?? Int64.max, $1.createdAt)
        }
        allMessages[conversationID] = Array(merged.suffix(Self.messageLimit))
        messagesRelay.accept(allMessages)
        persist()
    }

    func apply(_ event: ChatSocketEvent) {
        let message = ChatMessage(dto: event.payload)
        mergeMessages([message], conversationID: event.conversationId)

        lock.lock()
        defer { lock.unlock() }
        hiddenConversationIDs.remove(event.conversationId)
        guard let index = allConversations.firstIndex(where: {
            $0.id == event.conversationId
        }) else {
            persist()
            return
        }
        let current = allConversations[index]
        let unreadCount = message.senderBusinessID == current.businessID
            ? current.unreadCount + 1
            : current.unreadCount
        allConversations[index] = ChatConversation(
            id: current.id,
            businessID: current.businessID,
            name: current.name,
            lastMessage: message.body,
            avatarURL: current.avatarURL,
            unreadCount: unreadCount,
            isFriend: current.isFriend
        )
        publishConversations()
        persist()
    }

    func markRead(conversationID: UUID) {
        lock.lock()
        defer { lock.unlock() }
        switchCacheIfNeeded()
        guard let index = allConversations.firstIndex(where: {
            $0.id == conversationID
        }) else { return }
        let current = allConversations[index]
        allConversations[index] = ChatConversation(
            id: current.id,
            businessID: current.businessID,
            name: current.name,
            lastMessage: current.lastMessage,
            avatarURL: current.avatarURL,
            unreadCount: 0,
            isFriend: current.isFriend
        )
        publishConversations()
        persist()
    }

    func removeConversation(_ conversationID: UUID) {
        lock.lock()
        defer { lock.unlock() }
        switchCacheIfNeeded()
        hiddenConversationIDs.insert(conversationID)
        var messages = messagesRelay.value
        messages.removeValue(forKey: conversationID)
        messagesRelay.accept(messages)
        publishConversations()
        persist()
    }

    func clear() {
        lock.lock()
        defer { lock.unlock() }
        if let activeCacheKey {
            defaults.removeObject(forKey: activeCacheKey)
        }
        allConversations = []
        hiddenConversationIDs = []
        conversationsRelay.accept([])
        messagesRelay.accept([:])
    }

    private func switchCacheIfNeeded() {
        lock.lock()
        defer { lock.unlock() }
        let cacheKey = tokenStore.token.map(Self.cacheKey)
        guard cacheKey != activeCacheKey else { return }
        activeCacheKey = cacheKey
        guard let cacheKey,
              let data = defaults.data(forKey: cacheKey),
              let cache = try? decoder.decode(Cache.self, from: data) else {
            allConversations = []
            hiddenConversationIDs = []
            conversationsRelay.accept([])
            messagesRelay.accept([:])
            return
        }
        allConversations = cache.conversations
        hiddenConversationIDs = cache.hiddenConversationIDs
        messagesRelay.accept(Dictionary(
            uniqueKeysWithValues: cache.messageBuckets.map {
                ($0.conversationID, $0.messages)
            }
        ))
        publishConversations()
    }

    private func publishConversations() {
        conversationsRelay.accept(
            allConversations.filter { !hiddenConversationIDs.contains($0.id) }
        )
    }

    private func persist() {
        guard let activeCacheKey else { return }
        let cache = Cache(
            conversations: allConversations,
            messageBuckets: messagesRelay.value.map {
                MessageBucket(conversationID: $0.key, messages: $0.value)
            },
            hiddenConversationIDs: hiddenConversationIDs
        )
        guard let data = try? encoder.encode(cache) else { return }
        defaults.set(data, forKey: activeCacheKey)
    }

    private static func cacheKey(token: String) -> String {
        let digest = SHA256.hash(data: Data(token.utf8))
        return cacheKeyPrefix + digest.map { String(format: "%02x", $0) }.joined()
    }
}
