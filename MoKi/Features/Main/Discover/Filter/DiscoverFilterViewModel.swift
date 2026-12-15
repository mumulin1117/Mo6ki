import Foundation
import RxCocoa
import RxSwift

enum DiscoverFilterRoute {
    case cancel
    case apply(DiscoverFilter)
}

final class DiscoverFilterViewModel {
    struct Input {
        let load: Observable<Void>
        let closeTapped: Observable<Void>
        let applyTapped: Observable<Void>
        let resetTapped: Observable<Void>
        let dateTapped: Observable<DiscoverFilter.DatePreset>
        let customDateSelected: Observable<Date>
        let timeTapped: Observable<DiscoverFilter.TimePreset>
        let cityTapped: Observable<String>
        let mealPriceTapped: Observable<String>
        let customPriceRangeChanged: Observable<(Int, Int)>
        let dietaryTapped: Observable<String>
        let interestTapped: Observable<String>
        let socialTapped: Observable<String>
    }

    struct Output {
        let locations: Driver<[DiscoverLocation]>
        let mealPriceOptions: Driver<[ProfilePreferenceOption]>
        let dietaryOptions: Driver<[ProfilePreferenceOption]>
        let interestOptions: Driver<[InterestOption]>
        let socialOptions: Driver<[ProfilePreferenceOption]>
        let filter: Driver<DiscoverFilter>
        let applyTitle: Driver<String>
        let isLoading: Driver<Bool>
        let errorMessage: Signal<String>
        let route: Signal<DiscoverFilterRoute>
    }

    private let repository: ProfileSetupRepositoryType
    private let locations: [DiscoverLocation]
    private let initialFilter: DiscoverFilter
    private let filter: BehaviorRelay<DiscoverFilter>
    private let catalog = BehaviorRelay<ProfilePreferenceCatalog?>(value: nil)
    private let interests = BehaviorRelay<[InterestOption]>(value: [])
    private let loading = BehaviorRelay(value: false)
    private let error = PublishRelay<String>()
    private let route = PublishRelay<DiscoverFilterRoute>()
    private let disposeBag = DisposeBag()

    init(
        initialFilter: DiscoverFilter,
        locations: [DiscoverLocation],
        repository: ProfileSetupRepositoryType
    ) {
        self.initialFilter = initialFilter
        self.locations = locations
        self.repository = repository
        filter = BehaviorRelay(value: initialFilter)
    }

    func transform(input: Input) -> Output {
        input.load
            .withLatestFrom(loading.asObservable())
            .filter { !$0 }
            .flatMapLatest { [repository, loading, error] _ in
                Single.zip(repository.interests(), repository.preferenceCatalog())
                    .do(
                        onSubscribe: { loading.accept(true) },
                        onDispose: { loading.accept(false) }
                    )
                    .catch { requestError in
                        error.accept(requestError.localizedDescription)
                        return .never()
                    }
            }
            .subscribe(with: self, onNext: { owner, result in
                owner.interests.accept(result.0)
                owner.catalog.accept(result.1)
            })
            .disposed(by: disposeBag)

        input.dateTapped
            .subscribe(with: self, onNext: { owner, value in
                owner.update {
                    $0.datePreset = value
                    if value == .custom, $0.customDate == nil {
                        $0.customDate = Date()
                    }
                }
            })
            .disposed(by: disposeBag)
        input.customDateSelected
            .subscribe(with: self, onNext: { owner, date in
                owner.update {
                    $0.datePreset = .custom
                    $0.customDate = date
                }
            })
            .disposed(by: disposeBag)
        input.timeTapped
            .subscribe(with: self, onNext: { owner, value in
                owner.update { $0.timePreset = value }
            })
            .disposed(by: disposeBag)
        input.cityTapped
            .subscribe(with: self, onNext: { owner, value in
                owner.update { $0.cityCode = value }
            })
            .disposed(by: disposeBag)
        input.mealPriceTapped
            .subscribe(with: self, onNext: { owner, value in
                owner.update {
                    switch value {
                    case Self.anyCode:
                        $0.mealPriceCode = nil
                        $0.usesCustomPriceRange = false
                    case Self.customPriceCode:
                        $0.mealPriceCode = nil
                        $0.usesCustomPriceRange = true
                    default:
                        $0.mealPriceCode = value
                        $0.usesCustomPriceRange = false
                    }
                }
            })
            .disposed(by: disposeBag)
        input.customPriceRangeChanged
            .subscribe(with: self, onNext: { owner, range in
                owner.update {
                    $0.usesCustomPriceRange = true
                    $0.mealPriceCode = nil
                    $0.customPriceMinimum = range.0
                    $0.customPriceMaximum = range.1
                }
            })
            .disposed(by: disposeBag)
        input.dietaryTapped
            .subscribe(with: self, onNext: { owner, value in
                owner.update { filter in
                    Self.toggle(value, in: &filter.dietaryCodes)
                }
            })
            .disposed(by: disposeBag)
        input.interestTapped
            .subscribe(with: self, onNext: { owner, value in
                owner.update { filter in
                    Self.toggle(value, in: &filter.interestCodes)
                }
            })
            .disposed(by: disposeBag)
        input.socialTapped
            .subscribe(with: self, onNext: { owner, value in
                owner.update { filter in
                    Self.toggle(value, in: &filter.socialCodes)
                }
            })
            .disposed(by: disposeBag)
        input.resetTapped
            .subscribe(with: self, onNext: { owner, _ in
                let cityCode = owner.filter.value.cityCode
                owner.filter.accept(DiscoverFilter(cityCode: cityCode))
            })
            .disposed(by: disposeBag)
        input.closeTapped
            .map { DiscoverFilterRoute.cancel }
            .bind(to: route)
            .disposed(by: disposeBag)
        input.applyTapped
            .withLatestFrom(filter.asObservable())
            .map(DiscoverFilterRoute.apply)
            .bind(to: route)
            .disposed(by: disposeBag)

        return Output(
            locations: .just(locations),
            mealPriceOptions: catalog
                .map { $0?.mealPricePreferences ?? [] }
                .asDriver(onErrorJustReturn: []),
            dietaryOptions: catalog
                .map { $0?.dietaryPreferences.filter { $0.code != "no_preference" } ?? [] }
                .asDriver(onErrorJustReturn: []),
            interestOptions: interests.asDriver(),
            socialOptions: catalog
                .map { $0?.socialPreferences ?? [] }
                .asDriver(onErrorJustReturn: []),
            filter: filter.asDriver(),
            applyTitle: .just("Aplicar filtros"),
            isLoading: loading.asDriver(),
            errorMessage: error.asSignal(),
            route: route.asSignal()
        )
    }

    private func update(_ mutation: (inout DiscoverFilter) -> Void) {
        var value = filter.value
        mutation(&value)
        filter.accept(value)
    }

    private static func toggle(_ code: String, in values: inout Set<String>) {
        if code == anyCode {
            values.removeAll()
        } else if values.contains(code) {
            values.remove(code)
        } else {
            values.insert(code)
        }
    }

    static let anyCode = "__any__"
    static let customPriceCode = "__custom_price__"
}
