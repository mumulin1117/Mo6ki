import Foundation
import Moya
import RxMoya
import RxSwift

enum FriendRelationship: String, Decodable, Equatable {
    case friend
    case none
    case incomingRequest = "incoming_request"
    case outgoingRequest = "outgoing_request"
    case blocked
}

struct FriendPerson: Decodable, Equatable {
    let businessId: Int
    let name: String
    let avatarUrl: URL?
    let interestName: String?
    let interestIconUrl: URL?
    let relationship: FriendRelationship
}

struct IncomingFriendRequest: Decodable, Equatable {
    let requester: FriendPerson
}

struct FriendsOverview: Decodable, Equatable {
    let friends: [FriendPerson]
    let recentTablemates: [FriendPerson]
    let incomingRequests: [IncomingFriendRequest]
}

struct FriendProfileInterest: Decodable, Equatable {
    let name: String
    let iconUrl: URL?
}

struct FriendProfileDetails: Decodable, Equatable {
    let businessId: Int
    let name: String
    let avatarUrl: URL?
    let age: Int?
    let cityName: String?
    let bio: String?
    let relationship: FriendRelationship
    let dinnersTogether: Int
    let interests: [FriendProfileInterest]
}

protocol FriendsRepositoryType {
    func overview() -> Single<FriendsOverview>
    func profile(businessID: Int) -> Single<FriendProfileDetails>
    func sendRequest(to businessID: Int) -> Completable
    func acceptRequest(from businessID: Int) -> Completable
    func dismissRequest(from businessID: Int) -> Completable
    func cancelRequest(to businessID: Int) -> Completable
    func removeFriend(businessID: Int) -> Completable
    func reportUser(businessID: Int, category: String, details: String?) -> Completable
    func blockUser(businessID: Int) -> Completable
    func unblockUser(businessID: Int) -> Completable
}

final class FriendsRepository: FriendsRepositoryType {
    private let provider: MoyaProvider<FriendsAPI>

    init(provider: MoyaProvider<FriendsAPI>) {
        self.provider = provider
    }

    func overview() -> Single<FriendsOverview> {
        provider.rx.request(.overview)
            .map(FriendsOverview.self)
            .catch { .error(NetworkError.map($0)) }
    }

    func profile(businessID: Int) -> Single<FriendProfileDetails> {
        provider.rx.request(.profile(businessID: businessID))
            .map(FriendProfileDetails.self)
            .catch { .error(NetworkError.map($0)) }
    }

    func sendRequest(to businessID: Int) -> Completable {
        requestWithoutResponse(.sendRequest(businessID: businessID))
    }

    func acceptRequest(from businessID: Int) -> Completable {
        requestWithoutResponse(.acceptRequest(businessID: businessID))
    }

    func dismissRequest(from businessID: Int) -> Completable {
        requestWithoutResponse(.dismissRequest(businessID: businessID))
    }

    func cancelRequest(to businessID: Int) -> Completable {
        requestWithoutResponse(.cancelRequest(businessID: businessID))
    }

    func removeFriend(businessID: Int) -> Completable {
        requestWithoutResponse(.removeFriend(businessID: businessID))
    }

    func reportUser(
        businessID: Int,
        category: String,
        details: String?
    ) -> Completable {
        requestWithoutResponse(.reportUser(
            businessID: businessID,
            category: category,
            details: details
        ))
    }

    func blockUser(businessID: Int) -> Completable {
        requestWithoutResponse(.blockUser(businessID: businessID))
    }

    func unblockUser(businessID: Int) -> Completable {
        requestWithoutResponse(.unblockUser(businessID: businessID))
    }

    private func requestWithoutResponse(_ target: FriendsAPI) -> Completable {
        provider.rx.request(target)
            .flatMapCompletable { _ in .empty() }
            .catch { .error(NetworkError.map($0)) }
    }
}
