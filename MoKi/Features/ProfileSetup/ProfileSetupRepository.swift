import Foundation
import Moya
import RxMoya
import RxSwift

struct InterestOption: Decodable, Equatable {
    let code: String
    let name: String
    let iconUrl: URL?
    let description: String?
}

struct ProfileBasicsDraft: Equatable {
    let name: String
    let birthDate: Date
    let interestCodes: [String]
}

struct ProfilePreferenceOption: Decodable, Equatable {
    let code: String
    let name: String
    let description: String?
}

struct ProfilePreferenceCatalog: Decodable, Equatable {
    let mealPricePreferences: [ProfilePreferenceOption]
    let dietaryPreferences: [ProfilePreferenceOption]
    let foodRestrictions: [ProfilePreferenceOption]
    let languages: [ProfilePreferenceOption]
    let socialPreferences: [ProfilePreferenceOption]
}

struct ProfileSetupSubmission {
    let basics: ProfileBasicsDraft
    let mealPriceCode: String
    let dietaryCode: String
    let foodRestrictionCodes: [String]
    let foodRestrictionNotes: String?
    let languageCodes: [String]
    let socialCode: String
}

struct CurrentProfilePreferences: Decodable, Equatable {
    let mealPriceCode: String
    let dietaryCode: String
    let foodRestrictionCodes: [String]
    let foodRestrictionNotes: String?
    let languageCodes: [String]
    let interestCodes: [String]
    let socialCode: String
}

struct ProfilePreferencesUpdateSubmission {
    let mealPriceCode: String
    let dietaryCode: String
    let foodRestrictionCodes: [String]
    let foodRestrictionNotes: String?
    let languageCodes: [String]
    let interestCodes: [String]
    let socialCode: String
}

protocol ProfileSetupRepositoryType {
    func interests() -> Single<[InterestOption]>
    func preferenceCatalog() -> Single<ProfilePreferenceCatalog>
    func completeProfile(_ submission: ProfileSetupSubmission) -> Single<AuthenticatedUser>
    func currentPreferences() -> Single<CurrentProfilePreferences>
    func updatePreferences(
        _ submission: ProfilePreferencesUpdateSubmission
    ) -> Single<CurrentProfilePreferences>
}

final class ProfileSetupRepository: ProfileSetupRepositoryType {
    private let provider: MoyaProvider<ProfileSetupAPI>

    init(provider: MoyaProvider<ProfileSetupAPI>) {
        self.provider = provider
    }

    func interests() -> Single<[InterestOption]> {
        provider.rx.request(.interests)
            .map([InterestOption].self)
            .catch { .error(NetworkError.map($0)) }
    }

    func preferenceCatalog() -> Single<ProfilePreferenceCatalog> {
        provider.rx.request(.preferenceCatalog)
            .map(ProfilePreferenceCatalog.self)
            .catch { .error(NetworkError.map($0)) }
    }

    func completeProfile(_ submission: ProfileSetupSubmission) -> Single<AuthenticatedUser> {
        provider.rx.request(.completeProfile(submission))
        .map(AuthenticatedUser.self)
        .catch { .error(NetworkError.map($0)) }
    }

    func currentPreferences() -> Single<CurrentProfilePreferences> {
        provider.rx.request(.currentPreferences)
            .map(CurrentProfilePreferences.self)
            .catch { .error(NetworkError.map($0)) }
    }

    func updatePreferences(
        _ submission: ProfilePreferencesUpdateSubmission
    ) -> Single<CurrentProfilePreferences> {
        provider.rx.request(.updatePreferences(submission))
            .map(CurrentProfilePreferences.self)
            .catch { .error(NetworkError.map($0)) }
    }
}
