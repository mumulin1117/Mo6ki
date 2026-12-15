import Foundation
import Alamofire
import Moya

enum AuthAPI {
    case sendEmailCode(email: String)
    case login(email: String, code: String)
    case loginWithApple(AppleLoginSubmission)
    case currentUser
    case updateProfile(EditProfileSubmission)
    case updateAvatar(Data)
    case logout
    case deleteAccount
}

extension AuthAPI: TargetType {
    var baseURL: URL { AppEnvironment.apiBaseURL }

    var path: String {
        switch self {
        case .sendEmailCode:
            return "/auth/email/code"
        case .login:
            return "/auth/sessions/email"
        case .loginWithApple:
            return "/auth/sessions/apple"
        case .currentUser:
            return "/me"
        case .updateProfile:
            return "/me/profile"
        case .updateAvatar:
            return "/me/profile/avatar"
        case .logout:
            return "/auth/sessions/current"
        case .deleteAccount:
            return "/me"
        }
    }

    var method: Moya.Method {
        switch self {
        case .sendEmailCode, .login, .loginWithApple:
            return .post
        case .currentUser:
            return .get
        case .updateProfile:
            return .patch
        case .updateAvatar:
            return .put
        case .logout, .deleteAccount:
            return .delete
        }
    }

    var task: Task {
        switch self {
        case let .sendEmailCode(email):
            return .requestParameters(
                parameters: ["email": email],
                encoding: JSONEncoding.default
            )
        case let .login(email, code):
            return .requestParameters(
                parameters: ["email": email, "code": code],
                encoding: JSONEncoding.default
            )
        case let .loginWithApple(submission):
            return .requestParameters(
                parameters: [
                    "identityToken": submission.identityToken,
                    "authorizationCode": submission.authorizationCode,
                    "appleSubject": submission.appleSubject,
                    "email": submission.email ?? NSNull(),
                    "fullName": submission.fullName ?? NSNull()
                ],
                encoding: JSONEncoding.default
            )
        case let .updateProfile(submission):
            return .requestParameters(
                parameters: [
                    "name": submission.name,
                    "bio": submission.bio,
                    "interestCodes": submission.interestCodes
                ],
                encoding: JSONEncoding.default
            )
        case let .updateAvatar(data):
            return .uploadMultipart([
                MultipartFormData(
                    provider: .data(data),
                    name: "file",
                    fileName: "avatar.jpg",
                    mimeType: "image/jpeg"
                )
            ])
        case .currentUser, .logout, .deleteAccount:
            return .requestPlain
        }
    }

    var headers: [String: String]? {
        switch self {
        case .updateAvatar:
            return ["Accept": "application/json"]
        default:
            return ["Accept": "application/json", "Content-Type": "application/json"]
        }
    }

    var validationType: ValidationType { .successCodes }

    var requiresAuthorization: Bool {
        switch self {
        case .currentUser, .updateProfile, .updateAvatar, .logout, .deleteAccount:
            return true
        case .sendEmailCode, .login, .loginWithApple:
            return false
        }
    }

    var sampleData: Data { Data() }
}

extension AuthAPI: AuthorizableTarget {}
