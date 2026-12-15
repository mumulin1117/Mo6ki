import Foundation
import Alamofire
import Moya

enum GiftAPI {
    case catalog
}

extension GiftAPI: TargetType {
    var baseURL: URL { AppEnvironment.apiBaseURL }
    var path: String { "/gifts" }
    var method: Moya.Method { .get }
    var task: Task { .requestPlain }
    var headers: [String: String]? { ["Accept": "application/json"] }
    var validationType: ValidationType { .successCodes }
    var requiresAuthorization: Bool { true }
    var sampleData: Data { Data() }
}

extension GiftAPI: AuthorizableTarget {}
