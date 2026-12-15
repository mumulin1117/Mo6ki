import Alamofire
import Foundation
import Moya

enum ChatAPI {
    case conversations
    case messages(
        conversationID: UUID,
        beforeSequence: Int64?,
        afterSequence: Int64?,
        limit: Int
    )
    case markRead(conversationID: UUID)
}

extension ChatAPI: TargetType {
    var baseURL: URL { AppEnvironment.apiBaseURL }

    var path: String {
        switch self {
        case .conversations:
            return "/chats"
        case let .messages(conversationID, _, _, _):
            return "/chats/\(conversationID.uuidString)/messages"
        case let .markRead(conversationID):
            return "/chats/\(conversationID.uuidString)/read"
        }
    }

    var method: Moya.Method {
        switch self {
        case .conversations, .messages:
            return .get
        case .markRead:
            return .put
        }
    }

    var task: Task {
        switch self {
        case .conversations:
            return .requestPlain
        case let .messages(_, beforeSequence, afterSequence, limit):
            var parameters: [String: Any] = ["limit": limit]
            if let beforeSequence {
                parameters["beforeSeq"] = beforeSequence
            }
            if let afterSequence {
                parameters["afterSeq"] = afterSequence
            }
            return .requestParameters(parameters: parameters, encoding: URLEncoding.queryString)
        case .markRead:
            return .requestPlain
        }
    }

    var headers: [String: String]? { ["Accept": "application/json"] }
    var validationType: ValidationType { .successCodes }
    var requiresAuthorization: Bool { true }
    var sampleData: Data { Data() }
}

extension ChatAPI: AuthorizableTarget {}
