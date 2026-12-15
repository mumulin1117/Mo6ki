import Foundation
import Alamofire
import Moya

enum ProfileSetupAPI {
    case interests
    case preferenceCatalog
    case completeProfile(ProfileSetupSubmission)
    case currentPreferences
    case updatePreferences(ProfilePreferencesUpdateSubmission)
}

extension ProfileSetupAPI: TargetType {
    var baseURL: URL { AppEnvironment.apiBaseURL }

    var path: String {
        switch self {
        case .interests:
            return "/interests"
        case .preferenceCatalog:
            return "/profile-preferences"
        case .completeProfile:
            return "/me/profile"
        case .currentPreferences, .updatePreferences:
            return "/me/profile/preferences"
        }
    }

    var method: Moya.Method {
        switch self {
        case .interests, .preferenceCatalog, .currentPreferences:
            return .get
        case .completeProfile:
            return .put
        case .updatePreferences:
            return .patch
        }
    }

    var task: Task {
        switch self {
        case .interests, .preferenceCatalog, .currentPreferences:
            return .requestPlain
        case let .completeProfile(submission):
            return .requestParameters(
                parameters: [
                    "name": submission.basics.name,
                    "birth_date": Self.dateFormatter.string(from: submission.basics.birthDate),
                    "interest_codes": submission.basics.interestCodes,
                    "meal_price_code": submission.mealPriceCode,
                    "dietary_code": submission.dietaryCode,
                    "food_restriction_codes": submission.foodRestrictionCodes,
                    "food_restriction_notes": submission.foodRestrictionNotes ?? NSNull(),
                    "language_codes": submission.languageCodes,
                    "social_code": submission.socialCode
                ],
                encoding: JSONEncoding.default
            )
        case let .updatePreferences(submission):
            return .requestParameters(
                parameters: [
                    "mealPriceCode": submission.mealPriceCode,
                    "dietaryCode": submission.dietaryCode,
                    "foodRestrictionCodes": submission.foodRestrictionCodes,
                    "foodRestrictionNotes": submission.foodRestrictionNotes ?? NSNull(),
                    "languageCodes": submission.languageCodes,
                    "interestCodes": submission.interestCodes,
                    "socialCode": submission.socialCode
                ],
                encoding: JSONEncoding.default
            )
        }
    }

    var headers: [String: String]? {
        ["Accept": "application/json", "Content-Type": "application/json"]
    }

    var validationType: ValidationType { .successCodes }

    var requiresAuthorization: Bool {
        switch self {
        case .interests, .preferenceCatalog:
            return false
        case .completeProfile, .currentPreferences, .updatePreferences:
            return true
        }
    }

    var sampleData: Data { Data() }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

extension ProfileSetupAPI: AuthorizableTarget {}
