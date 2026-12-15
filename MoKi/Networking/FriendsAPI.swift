import Foundation
import Alamofire
import Moya

enum FriendsAPI {
    case overview
    case profile(businessID: Int)
    case sendRequest(businessID: Int)
    case acceptRequest(businessID: Int)
    case dismissRequest(businessID: Int)
    case cancelRequest(businessID: Int)
    case removeFriend(businessID: Int)
    case reportUser(businessID: Int, category: String, details: String?)
    case blockUser(businessID: Int)
    case unblockUser(businessID: Int)
}

extension FriendsAPI: TargetType {
    var baseURL: URL { AppEnvironment.apiBaseURL }

    var path: String {
        switch self {
        case .overview:
            return "/friends"
        case let .profile(businessID):
            return "/friends/profiles/\(businessID)"
        case let .sendRequest(businessID), let .dismissRequest(businessID):
            return "/friends/requests/\(businessID)"
        case let .acceptRequest(businessID):
            return "/friends/requests/\(businessID)/accept"
        case let .cancelRequest(businessID):
            return "/friends/requests/\(businessID)/cancel"
        case let .removeFriend(businessID):
            return "/friends/\(businessID)"
        case let .reportUser(businessID, _, _):
            return "/friends/reports/\(businessID)"
        case let .blockUser(businessID), let .unblockUser(businessID):
            return "/friends/blocks/\(businessID)"
        }
    }

    var method: Moya.Method {
        switch self {
        case .overview, .profile:
            return .get
        case .sendRequest, .acceptRequest, .reportUser, .blockUser:
            return .post
        case .dismissRequest, .cancelRequest, .removeFriend, .unblockUser:
            return .delete
        }
    }

    var task: Task {
        switch self {
        case let .reportUser(_, category, details):
            return .requestParameters(
                parameters: [
                    "category": category,
                    "details": details ?? NSNull()
                ],
                encoding: JSONEncoding.default
            )
        default:
            return .requestPlain
        }
    }
    var headers: [String: String]? { ["Accept": "application/json"] }
    var validationType: ValidationType { .successCodes }
    var requiresAuthorization: Bool { true }
    var sampleData: Data { Data() }
}

extension FriendsAPI: AuthorizableTarget {}
