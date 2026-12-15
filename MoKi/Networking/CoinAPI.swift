import Foundation
import Alamofire
import Moya

enum CoinAPI {
    case overview
    case createPurchaseOrder(productIdentifier: String)
    case completePurchase(orderID: UUID, proof: StoreKitPurchaseProof)
    case activity(limit: Int)
}

extension CoinAPI: TargetType {
    var baseURL: URL { AppEnvironment.apiBaseURL }

    var path: String {
        switch self {
        case .overview:
            return "/coins"
        case .createPurchaseOrder:
            return "/coins/purchase-orders"
        case let .completePurchase(orderID, _):
            return "/coins/purchase-orders/\(orderID.uuidString.lowercased())/complete"
        case .activity:
            return "/coins/activity"
        }
    }

    var method: Moya.Method {
        switch self {
        case .overview, .activity:
            return .get
        case .createPurchaseOrder, .completePurchase:
            return .post
        }
    }

    var task: Task {
        switch self {
        case .overview:
            return .requestPlain
        case let .createPurchaseOrder(productIdentifier):
            return .requestParameters(
                parameters: ["productId": productIdentifier],
                encoding: JSONEncoding.default
            )
        case let .completePurchase(_, proof):
            return .requestParameters(
                parameters: [
                    "appleTransactionId": proof.appleTransactionID,
                    "receiptData": proof.receiptData
                ],
                encoding: JSONEncoding.default
            )
        case let .activity(limit):
            return .requestParameters(
                parameters: ["limit": limit],
                encoding: URLEncoding.queryString
            )
        }
    }

    var headers: [String: String]? { ["Accept": "application/json"] }
    var validationType: ValidationType { .successCodes }
    var sampleData: Data { Data() }
    var requiresAuthorization: Bool { true }
}

extension CoinAPI: AuthorizableTarget {}

