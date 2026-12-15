import Foundation
import Alamofire
import Moya

struct DiscoverPlanQuery: Equatable {
    enum PriceMatchMode: String {
        case overlap
        case contained
    }

    let cityCode: String
    let startsAtFrom: String?
    let startsAtBefore: String?
    let weekdays: [Int]
    let startHourFrom: Int?
    let startHourBefore: Int?
    let timeZone: String
    let priceMinimum: String?
    let priceMaximum: String?
    let priceMatchMode: PriceMatchMode?
    let currencyCode: String?
    let interestCodes: [String]
    let dietaryCodes: [String]
    let socialCodes: [String]

    var parameters: [String: Any] {
        var parameters: [String: Any] = [
            "cityCode": cityCode,
            "timeZone": timeZone
        ]
        parameters["startsAtFrom"] = startsAtFrom
        parameters["startsAtBefore"] = startsAtBefore
        parameters["weekday"] = weekdays.isEmpty ? nil : weekdays
        parameters["startHourFrom"] = startHourFrom
        parameters["startHourBefore"] = startHourBefore
        parameters["priceMin"] = priceMinimum
        parameters["priceMax"] = priceMaximum
        parameters["priceMode"] = priceMatchMode?.rawValue
        parameters["currencyCode"] = currencyCode
        parameters["interestCode"] = interestCodes.isEmpty ? nil : interestCodes
        parameters["dietaryCode"] = dietaryCodes.isEmpty ? nil : dietaryCodes
        parameters["socialCode"] = socialCodes.isEmpty ? nil : socialCodes
        return parameters
    }
}

enum DiscoverAPI {
    case locations
    case planInvitees
    case plans(query: DiscoverPlanQuery)
    case createPlan(CreatePlanSubmission)
    case myPlans
    case planDetails(id: UUID)
    case sentInvitationDetails(id: UUID)
    case joinPlan(id: UUID)
    case confirmAttendance(id: UUID)
    case checkIn(id: UUID)
    case finishPlan(id: UUID)
    case markRestaurantBooked(id: UUID)
    case cancelMembership(id: UUID)
    case reportPlan(id: UUID, category: String, details: String?)
}

extension DiscoverAPI: TargetType {
    var baseURL: URL { AppEnvironment.apiBaseURL }

    var path: String {
        switch self {
        case .locations:
            return "/locations"
        case .planInvitees:
            return "/plans/invitees"
        case .plans:
            return "/plans"
        case .createPlan:
            return "/plans"
        case .myPlans:
            return "/me/plans"
        case let .planDetails(id):
            return "/plans/\(id.uuidString)"
        case let .sentInvitationDetails(id):
            return "/plans/\(id.uuidString)/sent-invitation"
        case let .joinPlan(id):
            return "/plans/\(id.uuidString)/membership"
        case let .confirmAttendance(id):
            return "/plans/\(id.uuidString)/attendance-confirmation"
        case let .checkIn(id):
            return "/plans/\(id.uuidString)/check-in"
        case let .finishPlan(id):
            return "/plans/\(id.uuidString)/finish"
        case let .markRestaurantBooked(id):
            return "/plans/\(id.uuidString)/restaurant-booking"
        case let .cancelMembership(id):
            return "/plans/\(id.uuidString)/membership"
        case let .reportPlan(id, _, _):
            return "/plans/\(id.uuidString)/reports"
        }
    }

    var method: Moya.Method {
        switch self {
        case .locations, .planInvitees, .plans, .myPlans, .planDetails,
             .sentInvitationDetails:
            return .get
        case .createPlan, .joinPlan, .confirmAttendance, .checkIn, .finishPlan,
             .markRestaurantBooked, .reportPlan:
            return .post
        case .cancelMembership:
            return .delete
        }
    }

    var task: Task {
        switch self {
        case .locations, .planInvitees, .myPlans:
            return .requestPlain
        case let .plans(query):
            return .requestParameters(
                parameters: query.parameters,
                encoding: URLEncoding(
                    destination: .queryString,
                    arrayEncoding: .noBrackets
                )
            )
        case let .createPlan(submission):
            return .requestParameters(
                parameters: submission.parameters,
                encoding: JSONEncoding.default
            )
        case .planDetails, .sentInvitationDetails, .joinPlan, .confirmAttendance,
             .checkIn, .finishPlan,
             .markRestaurantBooked, .cancelMembership:
            return .requestPlain
        case let .reportPlan(_, category, details):
            var parameters: [String: Any] = ["category": category]
            parameters["details"] = details
            return .requestParameters(
                parameters: parameters,
                encoding: JSONEncoding.default
            )
        }
    }

    var headers: [String: String]? { ["Accept": "application/json"] }

    var validationType: ValidationType { .successCodes }

    var requiresAuthorization: Bool { true }

    var sampleData: Data { Data() }
}

extension DiscoverAPI: AuthorizableTarget {}
