import Foundation
import Moya
import RxMoya
import RxSwift

struct DiscoverPlanUser: Decodable, Equatable {
    let businessId: Int
    let name: String?
    let avatarUrl: URL?
}

typealias PlanInvitee = DiscoverPlanUser

enum CreatePlanAccessMode: String, Equatable {
    case invitation
    case `public`
}

struct CreatePlanSubmission: Equatable {
    let title: String?
    let accessMode: CreatePlanAccessMode
    let capacity: Int
    let invitedBusinessIDs: [Int]
    let startsAt: Date
    let cityCode: String?
    let cityName: String?
    let areaName: String?
    let venueName: String?
    let priceMinimum: Int
    let priceMaximum: Int
    let currencyCode: String

    var parameters: [String: Any] {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var parameters: [String: Any] = [
            "accessMode": accessMode.rawValue,
            "capacity": capacity,
            "invitedBusinessIds": invitedBusinessIDs,
            "startsAt": formatter.string(from: startsAt),
            "priceMin": String(priceMinimum),
            "priceMax": String(priceMaximum),
            "currencyCode": currencyCode
        ]
        parameters["title"] = title
        parameters["cityCode"] = cityCode
        parameters["cityName"] = cityName
        parameters["areaName"] = areaName
        parameters["venueName"] = venueName
        return parameters
    }
}

struct CreatedPlan: Decodable, Equatable {
    let id: UUID
}

struct SentInvitationUser: Decodable, Equatable {
    let businessId: Int
    let name: String?
    let avatarUrl: URL?
    let status: String
}

struct SentInvitationDetail: Decodable, Equatable {
    let id: UUID
    let title: String
    let startsAt: String
    let city: String
    let capacity: Int
    let invitees: [SentInvitationUser]
}

struct DiscoverLocation: Decodable, Equatable {
    let countryCode: String
    let cityCode: String
    let city: String
}

struct DiscoverPlan: Decodable, Equatable {
    let id: UUID
    let kind: String
    let title: String
    let description: String?
    let coverImageUrl: URL?
    let countryCode: String
    let cityCode: String
    let city: String
    let areaName: String?
    let address: String?
    let venueName: String
    let startsAt: String
    let endsAt: String?
    let capacity: Int
    let activeUserCount: Int
    let remainingCapacity: Int
    let joinPolicy: String
    let priceMin: String?
    let priceMax: String?
    let currencyCode: String?
    let interestCodes: Set<String>
    let dietaryCodes: Set<String>
    let socialCodes: Set<String>
    let users: [DiscoverPlanUser]
}

struct MyPlan: Decodable, Equatable {
    let id: UUID
    let title: String
    let coverImageUrl: URL?
    let startsAt: String
    let areaName: String?
    let venueName: String
    let hostName: String?
    let category: String
    let status: String
    let joinPolicy: String
    let viewerIsHost: Bool
    let viewerMembershipStatus: String?
}

struct PlanDetailUser: Decodable, Equatable {
    let businessId: Int
    let name: String?
    let avatarUrl: URL?
    let isHost: Bool
    let isViewer: Bool
    let attendanceConfirmedAt: String?
    let checkedInAt: String?
}

struct PlanDetail: Decodable, Equatable {
    let id: UUID
    let kind: String
    let title: String
    let description: String?
    let coverImageUrl: URL?
    let status: String
    let displayState: String
    let countryCode: String
    let cityCode: String
    let city: String
    let areaName: String?
    let venueName: String?
    let address: String?
    let venueDetailsVisible: Bool
    let restaurantBookedAt: String?
    let startsAt: String
    let endsAt: String?
    let capacity: Int
    let activeUserCount: Int
    let remainingCapacity: Int
    let priceMin: String?
    let priceMax: String?
    let currencyCode: String?
    let viewerMembershipStatus: String?
    let viewerIsHost: Bool
    let viewerCheckedInAt: String?
    let viewerAttendanceConfirmedAt: String?
    let allMembersAttendanceConfirmed: Bool
    let canJoin: Bool
    let canConfirmAttendance: Bool
    let canCancelMembership: Bool
    let canCheckIn: Bool
    let canFinish: Bool
    let canMarkRestaurantBooked: Bool
    let users: [PlanDetailUser]
}

protocol DiscoverRepositoryType {
    func locations() -> Single<[DiscoverLocation]>
    func planInvitees() -> Single<[PlanInvitee]>
    func createPlan(_ submission: CreatePlanSubmission) -> Single<CreatedPlan>
    func plans(filter: DiscoverFilter) -> Single<[DiscoverPlan]>
    func myPlans() -> Single<[MyPlan]>
    func planDetails(id: UUID) -> Single<PlanDetail>
    func sentInvitationDetails(id: UUID) -> Single<SentInvitationDetail>
    func joinPlan(id: UUID) -> Completable
    func confirmAttendance(id: UUID) -> Completable
    func checkIn(id: UUID) -> Completable
    func finishPlan(id: UUID) -> Completable
    func markRestaurantBooked(id: UUID) -> Completable
    func cancelMembership(id: UUID) -> Completable
    func reportPlan(id: UUID, category: String, details: String?) -> Completable
}

final class DiscoverRepository: DiscoverRepositoryType {
    private let provider: MoyaProvider<DiscoverAPI>

    init(provider: MoyaProvider<DiscoverAPI>) {
        self.provider = provider
    }

    func locations() -> Single<[DiscoverLocation]> {
        provider.rx.request(.locations)
            .map([DiscoverLocation].self)
            .catch { .error(NetworkError.map($0)) }
    }

    func planInvitees() -> Single<[PlanInvitee]> {
        provider.rx.request(.planInvitees)
            .map([PlanInvitee].self)
            .catch { .error(NetworkError.map($0)) }
    }

    func createPlan(_ submission: CreatePlanSubmission) -> Single<CreatedPlan> {
        provider.rx.request(.createPlan(submission))
            .map(CreatedPlan.self)
            .catch { .error(NetworkError.map($0)) }
    }

    func plans(filter: DiscoverFilter) -> Single<[DiscoverPlan]> {
        provider.rx.request(.plans(query: filter.makePlanQuery()))
            .map([DiscoverPlan].self)
            .catch { .error(NetworkError.map($0)) }
    }

    func myPlans() -> Single<[MyPlan]> {
        provider.rx.request(.myPlans)
            .map([MyPlan].self)
            .catch { .error(NetworkError.map($0)) }
    }

    func planDetails(id: UUID) -> Single<PlanDetail> {
        provider.rx.request(.planDetails(id: id))
            .map(PlanDetail.self)
            .catch { .error(NetworkError.map($0)) }
    }

    func sentInvitationDetails(id: UUID) -> Single<SentInvitationDetail> {
        provider.rx.request(.sentInvitationDetails(id: id))
            .map(SentInvitationDetail.self)
            .catch { .error(NetworkError.map($0)) }
    }

    func joinPlan(id: UUID) -> Completable {
        requestWithoutResponse(.joinPlan(id: id))
    }

    func confirmAttendance(id: UUID) -> Completable {
        requestWithoutResponse(.confirmAttendance(id: id))
    }

    func checkIn(id: UUID) -> Completable {
        requestWithoutResponse(.checkIn(id: id))
    }

    func finishPlan(id: UUID) -> Completable {
        requestWithoutResponse(.finishPlan(id: id))
    }

    func markRestaurantBooked(id: UUID) -> Completable {
        requestWithoutResponse(.markRestaurantBooked(id: id))
    }

    func cancelMembership(id: UUID) -> Completable {
        requestWithoutResponse(.cancelMembership(id: id))
    }

    func reportPlan(id: UUID, category: String, details: String?) -> Completable {
        requestWithoutResponse(.reportPlan(id: id, category: category, details: details))
    }

    private func requestWithoutResponse(_ target: DiscoverAPI) -> Completable {
        provider.rx.request(target)
            .flatMapCompletable { _ in .empty() }
            .catch { .error(NetworkError.map($0)) }
    }
}
