import Foundation
import Moya
import RxMoya
import RxSwift

struct AuthenticatedUserInterest: Decodable, Equatable {
    let code: String
    let name: String
    let iconUrl: String?
}

struct EditProfileSubmission {
    let name: String
    let bio: String?
    let interestCodes: [String]
}

struct AuthenticatedUser: Decodable {
    let businessId: Int
    let email: String?
    let status: String
    let name: String?
    let birthDate: String?
    let bio: String?
    let avatarUrl: String?
    let cityCode: String?
    let cityName: String?
    let interests: [AuthenticatedUserInterest]
    let balanceCoins: Int
    let profileCompleted: Bool
}

struct EmailCodeDelivery: Decodable {
    let sent: Bool
    let retryAfterSeconds: Int
}

struct EmailSession: Decodable {
    let token: String
    let user: AuthenticatedUser
}

protocol AuthRepositoryType {
    func sendEmailCode(to email: String) -> Single<EmailCodeDelivery>
    func login(email: String, code: String) -> Single<EmailSession>
    func loginWithApple(_ submission: AppleLoginSubmission) -> Single<EmailSession>
    func currentUser() -> Single<AuthenticatedUser>
    func updateProfile(_ submission: EditProfileSubmission) -> Single<AuthenticatedUser>
    func updateAvatar(_ imageData: Data) -> Single<AuthenticatedUser>
    func logout() -> Completable
    func deleteAccount() -> Completable
}

final class AuthRepository: AuthRepositoryType {
    private let provider: MoyaProvider<AuthAPI>

    init(provider: MoyaProvider<AuthAPI>) {
        self.provider = provider
    }

    func sendEmailCode(to email: String) -> Single<EmailCodeDelivery> {
        provider.rx.request(.sendEmailCode(email: email))
            .map(EmailCodeDelivery.self)
            .catch { .error(NetworkError.map($0)) }
    }

    func login(email: String, code: String) -> Single<EmailSession> {
        provider.rx.request(.login(email: email, code: code))
            .map(EmailSession.self)
            .catch { .error(NetworkError.map($0)) }
    }

    func loginWithApple(_ submission: AppleLoginSubmission) -> Single<EmailSession> {
        provider.rx.request(.loginWithApple(submission))
            .map(EmailSession.self)
            .catch { .error(NetworkError.map($0)) }
    }

    func currentUser() -> Single<AuthenticatedUser> {
        provider.rx.request(.currentUser)
            .map(AuthenticatedUser.self)
            .catch { .error(NetworkError.map($0)) }
    }

    func updateProfile(_ submission: EditProfileSubmission) -> Single<AuthenticatedUser> {
        provider.rx.request(.updateProfile(submission))
            .map(AuthenticatedUser.self)
            .catch { .error(NetworkError.map($0)) }
    }

    func updateAvatar(_ imageData: Data) -> Single<AuthenticatedUser> {
        provider.rx.request(.updateAvatar(imageData))
            .map(AuthenticatedUser.self)
            .catch { .error(NetworkError.map($0)) }
    }

    func logout() -> Completable {
        provider.rx.request(.logout)
            .map { _ in () }
            .catch { .error(NetworkError.map($0)) }
            .asCompletable()
    }

    func deleteAccount() -> Completable {
        provider.rx.request(.deleteAccount)
            .map { _ in () }
            .catch { .error(NetworkError.map($0)) }
            .asCompletable()
    }
}
