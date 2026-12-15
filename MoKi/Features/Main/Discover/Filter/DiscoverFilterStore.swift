import Foundation

protocol DiscoverFilterStoring {
    var currentFilter: DiscoverFilter? { get }

    func save(_ filter: DiscoverFilter)
}

final class DiscoverFilterStore: DiscoverFilterStoring {
    private(set) var currentFilter: DiscoverFilter?

    func save(_ filter: DiscoverFilter) {
        currentFilter = filter
    }
}
