import Foundation

enum ChatMessageContent {
    static let videoCallRequestBody = "Solicitud de videollamada"
}

struct ChatConversationDTO: Decodable {
    let id: UUID
    let businessId: Int
    let name: String
    let avatarUrl: URL?
    let lastMessage: String
    let lastMessageSeq: Int64
    let unreadCount: Int
    let isFriend: Bool
    let updatedAt: String
}

struct ChatMessageDTO: Decodable, Equatable {
    let id: UUID
    let clientMessageId: UUID
    let conversationId: UUID
    let senderBusinessId: Int
    let senderName: String
    let senderAvatarUrl: URL?
    let sequence: Int64
    let type: String
    let body: String
    let gift: ChatGiftDTO?
    let createdAt: String
}

struct ChatGiftDTO: Decodable, Equatable {
    let id: Int
    let code: String
    let name: String
    let priceCoins: Int
    let imageUrl: URL
}

struct ChatGift: Codable, Equatable {
    let id: Int
    let code: String
    let name: String
    let priceCoins: Int
    let imageURL: URL
}

enum ChatMessageDeliveryState: String, Codable, Equatable {
    case sending
    case sent
    case failed
}

struct ChatMessage: Codable, Equatable {
    let id: UUID?
    let clientMessageID: UUID
    let conversationID: UUID?
    let senderBusinessID: Int
    let senderName: String
    let senderAvatarURL: URL?
    let sequence: Int64?
    let body: String
    let gift: ChatGift?
    let createdAt: String
    let deliveryState: ChatMessageDeliveryState
}

extension ChatMessage {
    init(dto: ChatMessageDTO) {
        id = dto.id
        clientMessageID = dto.clientMessageId
        conversationID = dto.conversationId
        senderBusinessID = dto.senderBusinessId
        senderName = dto.senderName
        senderAvatarURL = dto.senderAvatarUrl
        sequence = dto.sequence
        body = dto.body
        gift = dto.gift.map {
            ChatGift(
                id: $0.id,
                code: $0.code,
                name: $0.name,
                priceCoins: $0.priceCoins,
                imageURL: $0.imageUrl
            )
        }
        createdAt = dto.createdAt
        deliveryState = .sent
    }
}

struct ChatSocketEvent: Decodable {
    let eventId: UUID
    let type: String
    let conversationId: UUID
    let sequence: Int64
    let payload: ChatMessageDTO
}

struct ChatSocketErrorEvent: Decodable {
    let type: String
    let code: String
    let clientMessageId: UUID?
}

struct ChatSendMessagePayload: Encodable {
    let clientMessageId: UUID
    let conversationId: UUID?
    let recipientBusinessId: Int?
    let body: String
}

struct ChatSendGiftPayload: Encodable {
    let clientMessageId: UUID
    let conversationId: UUID?
    let recipientBusinessId: Int?
    let giftId: Int
}

struct ChatSocketCommand: Encodable {
    let type: String
    let payload: Payload

    enum Payload: Encodable {
        case message(ChatSendMessagePayload)
        case gift(ChatSendGiftPayload)

        func encode(to encoder: Encoder) throws {
            switch self {
            case let .message(payload):
                try payload.encode(to: encoder)
            case let .gift(payload):
                try payload.encode(to: encoder)
            }
        }
    }
}
