import Foundation
import RxCocoa
import RxSwift

enum DiscoverRoute {
    case createPlan
    case myDinners
    case planDetails(id: UUID)
    case selectLocation(
        locations: [DiscoverLocation],
        selectedLocation: DiscoverLocation?
    )
    case filter(
        initialFilter: DiscoverFilter,
        locations: [DiscoverLocation]
    )
}

enum DiscoverEmptyState: Equatable {
    case hidden
    case noPlans
    case noFilterMatches
    case unavailable
}

struct DiscoverUserContent {
    let name: String
    let avatarURL: URL?
}

struct DiscoverDinnerContent {
    let city: String
    let eyebrow: String
    let title: String
    let locationSummary: String
    let userCountSummary: String
    let seatsRemaining: String
    let weekday: String
    let date: String
    let startLabel: String
    let startTime: String
    let estimateLabel: String
    let price: String
    let priceSuffix: String
    let paymentNote: String
    let coverImageURL: URL?
    let users: [DiscoverUserContent]
    let capacity: Int
}

struct DiscoverCardStackContent {
    let current: DiscoverDinnerContent
    let next: DiscoverDinnerContent
}

final class DiscoverViewModel {
    struct Input {
        let load: Observable<Void>
        let dismissTapped: Observable<Void>
        let createPlanTapped: Observable<Void>
        let myDinnersTapped: Observable<Void>
        let locationTapped: Observable<Void>
        let locationSelected: Observable<DiscoverLocation>
        let filterTapped: Observable<Void>
        let filterApplied: Observable<DiscoverFilter>
        let clearFiltersTapped: Observable<Void>
        let planTapped: Observable<Void>
    }

    struct Output {
        let selectedCity: Driver<String?>
        let cards: Driver<DiscoverCardStackContent?>
        let isLoading: Driver<Bool>
        let emptyState: Driver<DiscoverEmptyState>
        let hasActiveFilter: Driver<Bool>
        let errorMessage: Signal<String>
        let route: Signal<DiscoverRoute>
    }

    private let repository: DiscoverRepositoryType
    private let filterStore: DiscoverFilterStoring
    private let availableLocations = BehaviorRelay<[DiscoverLocation]>(value: [])
    private let selectedLocation = BehaviorRelay<DiscoverLocation?>(value: nil)
    private let plans = BehaviorRelay<[DiscoverPlan]>(value: [])
    private let selectedFilter: BehaviorRelay<DiscoverFilter?>
    private let currentIndex = BehaviorRelay(value: 0)
    private let loading = BehaviorRelay(value: false)
    private let loadFailed = BehaviorRelay(value: false)
    private let error = PublishRelay<String>()
    private let disposeBag = DisposeBag()

    init(repository: DiscoverRepositoryType, filterStore: DiscoverFilterStoring) {
        self.repository = repository
        self.filterStore = filterStore
        selectedFilter = BehaviorRelay(value: filterStore.currentFilter)
    }

    func transform(input: Input) -> Output {
        input.load
            .withLatestFrom(loading.asObservable())
            .filter { !$0 }
            .flatMapLatest { [repository, filterStore, loading, error, loadFailed] _ in
                repository.locations()
                    .flatMap { locations -> Single<(
                        [DiscoverLocation],
                        DiscoverLocation?,
                        DiscoverFilter?,
                        [DiscoverPlan]
                    )> in
                        let storedFilter = filterStore.currentFilter
                        let selectedLocation = storedFilter.flatMap { filter in
                            locations.first { $0.cityCode == filter.cityCode }
                        } ?? locations.first
                        let restoredFilter = selectedLocation.map { location in
                            if storedFilter?.cityCode == location.cityCode {
                                return storedFilter ?? DiscoverFilter(cityCode: location.cityCode)
                            }
                            return DiscoverFilter(cityCode: location.cityCode)
                        }
                        guard let restoredFilter else {
                            return .just((locations, selectedLocation, nil, []))
                        }
                        return repository.plans(filter: restoredFilter)
                            .map { (locations, selectedLocation, restoredFilter, $0) }
                    }
                    .do(
                        onSubscribe: { loading.accept(true) },
                        onDispose: { loading.accept(false) }
                    )
                    .catch { requestError in
                        error.accept(requestError.localizedDescription)
                        loadFailed.accept(true)
                        return .just(([], nil, nil, []))
                    }
            }
            .subscribe(with: self, onNext: { owner, result in
                let (locations, selectedLocation, restoredFilter, plans) = result
                owner.availableLocations.accept(locations)
                owner.selectedLocation.accept(selectedLocation)
                owner.selectedFilter.accept(restoredFilter)
                if selectedLocation != nil {
                    owner.loadFailed.accept(false)
                }
                if let restoredFilter {
                    owner.filterStore.save(restoredFilter)
                }
                owner.currentIndex.accept(0)
                owner.plans.accept(plans)
            })
            .disposed(by: disposeBag)

        let locationFilters = input.locationSelected
            .withLatestFrom(selectedFilter.asObservable()) { location, currentFilter in
                var filter = currentFilter ?? DiscoverFilter(cityCode: location.cityCode)
                filter.cityCode = location.cityCode
                return filter
            }
        let clearedFilters = input.clearFiltersTapped
            .withLatestFrom(selectedLocation.compactMap { $0 })
            .map { DiscoverFilter(cityCode: $0.cityCode) }
        let requestedFilters = Observable.merge(
            input.filterApplied,
            locationFilters,
            clearedFilters
        )
        .share()

        requestedFilters
            .subscribe(with: self, onNext: { owner, filter in
                owner.selectedFilter.accept(filter)
                owner.filterStore.save(filter)
                if let location = owner.availableLocations.value.first(where: {
                    $0.cityCode == filter.cityCode
                }) {
                    owner.selectedLocation.accept(location)
                }
                owner.currentIndex.accept(0)
                owner.loadFailed.accept(false)
                owner.loading.accept(true)
            })
            .disposed(by: disposeBag)

        requestedFilters
            .flatMapLatest { [repository, error] filter in
                repository.plans(filter: filter)
                    .map(Optional.some)
                    .catch { requestError in
                        error.accept(requestError.localizedDescription)
                        return .just(nil)
                    }
            }
            .subscribe(with: self, onNext: { owner, result in
                owner.loading.accept(false)
                guard let plans = result else {
                    owner.loadFailed.accept(true)
                    return
                }
                owner.loadFailed.accept(false)
                owner.plans.accept(plans)
            })
            .disposed(by: disposeBag)

        let state = Observable.combineLatest(
            plans.asObservable(),
            currentIndex.asObservable()
        )
        .share(replay: 1, scope: .whileConnected)

        input.dismissTapped
            .withLatestFrom(state)
            .filter { plans, _ in !plans.isEmpty }
            .map { plans, index in (index + 1) % plans.count }
            .bind(to: currentIndex)
            .disposed(by: disposeBag)

        let cards = state
            .map { plans, index -> DiscoverCardStackContent? in
                guard plans.indices.contains(index) else { return nil }
                let nextIndex = (index + 1) % plans.count
                return DiscoverCardStackContent(
                    current: Self.makeContent(from: plans[index]),
                    next: Self.makeContent(from: plans[nextIndex])
                )
            }

        let locationRoute = input.locationTapped
            .withLatestFrom(
                Observable.combineLatest(
                    availableLocations.asObservable(),
                    selectedLocation.asObservable()
                )
            )
            .filter { !$0.0.isEmpty }
            .map { locations, selectedLocation in
                DiscoverRoute.selectLocation(
                    locations: locations,
                    selectedLocation: selectedLocation
                )
            }

        let filterRoute = input.filterTapped
            .withLatestFrom(
                Observable.combineLatest(
                    selectedFilter.compactMap { $0 },
                    availableLocations.asObservable()
                )
            )
            .map { filter, locations in
                DiscoverRoute.filter(
                    initialFilter: filter,
                    locations: locations
                )
            }

        let planDetailsRoute = input.planTapped
            .withLatestFrom(state)
            .compactMap { plans, index in plans.indices.contains(index) ? plans[index].id : nil }
            .map(DiscoverRoute.planDetails)

        return Output(
            selectedCity: selectedLocation
                .map { $0?.city }
                .distinctUntilChanged()
                .asDriver(onErrorJustReturn: nil),
            cards: cards.asDriver(onErrorJustReturn: nil),
            isLoading: loading.asDriver(),
            emptyState: Observable.combineLatest(
                plans.asObservable(),
                loading.asObservable(),
                selectedFilter.asObservable(),
                loadFailed.asObservable()
            ) { plans, isLoading, filter, loadFailed in
                guard !isLoading else { return DiscoverEmptyState.hidden }
                guard !loadFailed else { return .unavailable }
                guard plans.isEmpty else { return DiscoverEmptyState.hidden }
                return filter?.hasRefinements == true
                    ? DiscoverEmptyState.noFilterMatches
                    : DiscoverEmptyState.noPlans
            }
            .asDriver(onErrorJustReturn: .noPlans),
            hasActiveFilter: selectedFilter
                .map { $0?.hasRefinements == true }
                .distinctUntilChanged()
                .asDriver(onErrorJustReturn: false),
            errorMessage: error.asSignal(),
            route: Observable.merge(
                input.createPlanTapped.map { DiscoverRoute.createPlan },
                input.myDinnersTapped.map { DiscoverRoute.myDinners },
                planDetailsRoute,
                locationRoute,
                filterRoute
            )
                .asSignal(onErrorSignalWith: .empty())
        )
    }

    private static func makeContent(from plan: DiscoverPlan) -> DiscoverDinnerContent {
        let startsAt = parseDate(plan.startsAt)
        let price = priceText(
            minimum: plan.priceMin,
            maximum: plan.priceMax,
            currencyCode: plan.currencyCode
        )
        return DiscoverDinnerContent(
            city: plan.city,
            eyebrow: eyebrow(for: plan.kind),
            title: plan.title,
            locationSummary: locationSummary(for: plan),
            userCountSummary: "\(plan.activeUserCount)/\(plan.capacity) personas",
            seatsRemaining: "\(plan.remainingCapacity) lugares disponibles",
            weekday: startsAt.map(weekdayFormatter.string) ?? "",
            date: startsAt.map(dateFormatter.string) ?? "",
            startLabel: "EMPIEZA A LAS",
            startTime: startsAt.map(timeFormatter.string) ?? "",
            estimateLabel: "Costo estimado",
            price: price,
            priceSuffix: price.isEmpty ? "" : "/ persona",
            paymentNote: "Unirse es gratis · Paga tu consumo en el lugar",
            coverImageURL: plan.coverImageUrl,
            users: plan.users.map {
                DiscoverUserContent(name: $0.name ?? "Invitado", avatarURL: $0.avatarUrl)
            },
            capacity: plan.capacity
        )
    }

    private static func locationSummary(for plan: DiscoverPlan) -> String {
        [plan.areaName, plan.venueName]
            .compactMap { value in
                guard let value, !value.isEmpty else { return nil }
                return value
            }
            .joined(separator: " · ")
    }

    private static func parseDate(_ value: String) -> Date? {
        fractionalISO8601Formatter.date(from: value)
            ?? iso8601Formatter.date(from: value)
    }

    private static func eyebrow(for kind: String) -> String {
        kind == "coffee" ? "BUEN CAFÉ, NUEVAS AMISTADES" : "BUENA COMIDA, NUEVAS AMISTADES"
    }

    private static func priceText(
        minimum: String?,
        maximum: String?,
        currencyCode: String?
    ) -> String {
        guard let minimum, let maximum, let currencyCode else { return "" }
        let symbol: String
        switch currencyCode {
        case "USD": symbol = "$"
        case "EUR": symbol = "€"
        case "GBP": symbol = "£"
        case "CNY": symbol = "¥"
        default: symbol = "\(currencyCode) "
        }
        return "\(symbol)\(compactPrice(minimum))–\(compactPrice(maximum))"
    }

    private static func compactPrice(_ value: String) -> String {
        value.hasSuffix(".00") ? String(value.dropLast(3)) : value
    }

    private static let iso8601Formatter = ISO8601DateFormatter()

    private static let fractionalISO8601Formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let weekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_MX")
        formatter.dateFormat = "EEEE"
        return formatter
    }()

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_MX")
        formatter.setLocalizedDateFormatFromTemplate("MMM d")
        return formatter
    }()

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_MX")
        formatter.setLocalizedDateFormatFromTemplate("jm")
        return formatter
    }()
}
