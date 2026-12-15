import Foundation
import RxCocoa
import RxSwift

enum CoinRoute: Equatable {
    case activity
    case packages([CoinPurchaseOption])
}

struct CoinContent: Equatable {
    let balanceText: String
    let purchaseOptions: [CoinPurchaseOption]
}

final class CoinViewModel {
    struct Input {
        let load: Observable<Void>
        let getCoinsTapped: Observable<Void>
        let activityTapped: Observable<Void>
    }

    struct Output {
        let content: Driver<CoinContent?>
        let isLoading: Driver<Bool>
        let canPurchase: Driver<Bool>
        let errorMessage: Signal<String>
        let route: Signal<CoinRoute>
    }

    private let repository: CoinRepositoryType
    private let refreshStore: CoinRefreshStoring
    private let content = BehaviorRelay<CoinContent?>(value: nil)
    private let loading = BehaviorRelay(value: false)
    private let error = PublishRelay<String>()
    private let disposeBag = DisposeBag()

    init(repository: CoinRepositoryType, refreshStore: CoinRefreshStoring) {
        self.repository = repository
        self.refreshStore = refreshStore
    }

    func transform(input: Input) -> Output {
        Observable.merge(input.load, refreshStore.refresh)
            .withLatestFrom(loading.asObservable())
            .filter { !$0 }
            .flatMapLatest { [repository, loading, error] _ in
                repository.loadOverview()
                    .map(Optional.some)
                    .do(
                        onSubscribe: { loading.accept(true) },
                        onDispose: { loading.accept(false) }
                    )
                    .catch { requestError in
                        error.accept(requestError.localizedDescription)
                        return .just(nil)
                    }
            }
            .compactMap { $0 }
            .map { overview in
                CoinContent(
                    balanceText: String(overview.balance),
                    purchaseOptions: overview.purchaseOptions
                )
            }
            .bind(to: content)
            .disposed(by: disposeBag)

        let route = Observable.merge(
            input.activityTapped.map { CoinRoute.activity },
            input.getCoinsTapped
                .withLatestFrom(content.asObservable().compactMap { $0 })
                .map { CoinRoute.packages($0.purchaseOptions) }
        )
            .asSignal(onErrorSignalWith: .empty())

        return Output(
            content: content.asDriver(),
            isLoading: loading.asDriver(),
            canPurchase: content
                .map { $0?.purchaseOptions.isEmpty == false }
                .asDriver(onErrorJustReturn: false),
            errorMessage: error.asSignal(),
            route: route
        )
    }
}

