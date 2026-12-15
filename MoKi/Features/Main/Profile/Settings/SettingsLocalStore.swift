import Foundation
import RxCocoa

enum SavedRequestKind: String, Codable, Equatable {
    case support = "Support note"
    case report = "Concern note"

    var displayTitle: String {
        switch self {
        case .support: return "Nota de ayuda"
        case .report: return "Nota de denuncia"
        }
    }
}

struct SavedRequest: Codable, Equatable, Identifiable {
    let id: UUID
    let kind: SavedRequestKind
    let createdAt: Date
    let message: String
    let category: String?
}

struct BlockedPerson: Codable, Equatable, Identifiable {
    let id: Int
    let name: String
    let avatarURL: URL?
}

protocol SettingsLocalStoring: AnyObject {
    var savedRequests: Driver<[SavedRequest]> { get }
    var blockedPeople: Driver<[BlockedPerson]> { get }
    func saveBlockedPerson(_ person: BlockedPerson)
    func saveSupportRequest(message: String)
    func saveReport(category: String, details: String?)
    func unblock(personID: Int)
    func clearAll()
}

final class SettingsLocalStore: SettingsLocalStoring {
    private enum Key {
        static let savedRequests = "moki.settings.savedRequests"
        static let blockedPeople = "moki.settings.blockedPeople"
    }

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let requestsRelay: BehaviorRelay<[SavedRequest]>
    private let blockedRelay: BehaviorRelay<[BlockedPerson]>

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        requestsRelay = BehaviorRelay(
            value: Self.decode([SavedRequest].self, key: Key.savedRequests, defaults: defaults)
        )
        blockedRelay = BehaviorRelay(
            value: Self.decode([BlockedPerson].self, key: Key.blockedPeople, defaults: defaults)
        )
    }

    var savedRequests: Driver<[SavedRequest]> { requestsRelay.asDriver() }
    var blockedPeople: Driver<[BlockedPerson]> { blockedRelay.asDriver() }

    func saveBlockedPerson(_ person: BlockedPerson) {
        let people = [person] + blockedRelay.value.filter { $0.id != person.id }
        persist(people, relay: blockedRelay, key: Key.blockedPeople)
    }

    func saveSupportRequest(message: String) {
        append(SavedRequest(
            id: UUID(),
            kind: .support,
            createdAt: Date(),
            message: message,
            category: nil
        ))
    }

    func saveReport(category: String, details: String?) {
        append(SavedRequest(
            id: UUID(),
            kind: .report,
            createdAt: Date(),
            message: details?.isEmpty == false ? details! : category,
            category: category
        ))
    }

    func unblock(personID: Int) {
        persist(blockedRelay.value.filter { $0.id != personID }, relay: blockedRelay, key: Key.blockedPeople)
    }

    func clearAll() {
        persist([], relay: requestsRelay, key: Key.savedRequests)
        persist([], relay: blockedRelay, key: Key.blockedPeople)
    }

    private func append(_ request: SavedRequest) {
        persist([request] + requestsRelay.value, relay: requestsRelay, key: Key.savedRequests)
    }

    private func persist<Value: Codable>(
        _ value: [Value],
        relay: BehaviorRelay<[Value]>,
        key: String
    ) {
        relay.accept(value)
        guard let data = try? encoder.encode(value) else { return }
        defaults.set(data, forKey: key)
    }

    private static func decode<Value: Decodable>(
        _ type: [Value].Type,
        key: String,
        defaults: UserDefaults
    ) -> [Value] {
        guard let data = defaults.data(forKey: key),
              let value = try? JSONDecoder().decode(type, from: data) else { return [] }
        return value
    }
}
