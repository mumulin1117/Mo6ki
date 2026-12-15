import Foundation
import RxCocoa
import RxSwift
import StoreKit

enum CoinPackageSelectionRoute: Equatable {
    case close
    case purchased
}

struct CoinPackageSelectionContent: Equatable {
    let options: [CoinPurchaseOption]
    let selectedCode: String?
}

final class CoinPackageSelectionViewModel {
    struct Input {
        let closeTapped: Observable<Void>
        let optionSelected: Observable<String>
        let actionTapped: Observable<Void>
    }

    struct Output {
        let content: Driver<CoinPackageSelectionContent>
        let isActionEnabled: Driver<Bool>
        let isPurchasing: Driver<Bool>
        let errorMessage: Signal<String>
        let route: Signal<CoinPackageSelectionRoute>
    }

    private let options: [CoinPurchaseOption]
    private let selectedCode: BehaviorRelay<String?>
    private let repository: CoinRepositoryType
    private let storeKit: StoreKitPurchasing
    private let refreshStore: CoinRefreshStoring
    private let purchasing = BehaviorRelay(value: false)
    private let error = PublishRelay<String>()
    private let route = PublishRelay<CoinPackageSelectionRoute>()
    private let disposeBag = DisposeBag()

    init(
        options: [CoinPurchaseOption],
        repository: CoinRepositoryType,
        storeKit: StoreKitPurchasing,
        refreshStore: CoinRefreshStoring
    ) {
        self.options = options
        self.repository = repository
        self.storeKit = storeKit
        self.refreshStore = refreshStore
        selectedCode = BehaviorRelay(value: options.first?.code)
    }

    func transform(input: Input) -> Output {
        input.optionSelected
            .filter { [options] code in options.contains { $0.code == code } }
            .map(Optional.some)
            .bind(to: selectedCode)
            .disposed(by: disposeBag)

        let content = selectedCode
            .map { [options] code in
                CoinPackageSelectionContent(options: options, selectedCode: code)
            }
            .asDriver(onErrorJustReturn: CoinPackageSelectionContent(
                options: options,
                selectedCode: options.first?.code
            ))

        input.actionTapped
            .withLatestFrom(Observable.combineLatest(
                selectedCode.asObservable(),
                purchasing.asObservable()
            ))
            .compactMap { [options] value -> CoinPurchaseOption? in
                let (selectedCode, isPurchasing) = value
                guard !isPurchasing, let selectedCode else { return nil }
                return options.first { $0.code == selectedCode }
            }
            .flatMapLatest { [repository, storeKit, purchasing, error] option in
                repository.createPurchaseOrder(productIdentifier: option.code)
                    .flatMap { order in
                        storeKit.purchase(
                            productIdentifier: order.productIdentifier,
                            orderID: order.id
                        )
                    }
                    .flatMap { proof in
                        repository.completePurchase(proof: proof)
                            .map { (proof, $0) }
                    }
                    .do(
                        onSubscribe: { purchasing.accept(true) },
                        onDispose: { purchasing.accept(false) }
                    )
                    .map(Optional.some)
                    .catch { purchaseError in
                        let storeError = purchaseError as NSError
                        if storeError.domain != SKError.errorDomain
                            || storeError.code != SKError.paymentCancelled.rawValue {
                            error.accept(purchaseError.localizedDescription)
                        }
                        return .just(nil)
                    }
            }
            .compactMap { $0 }
            .subscribe(with: self) { owner, value in
                let (proof, result) = value
                guard result.creditedCoins > 0 else { return }
                owner.storeKit.finish(appleTransactionID: proof.appleTransactionID)
                owner.refreshStore.notifyPurchaseCompleted()
                owner.route.accept(.purchased)
            }
            .disposed(by: disposeBag)

        return Output(
            content: content,
            isActionEnabled: Observable.combineLatest(
                selectedCode.asObservable(),
                purchasing.asObservable()
            ) { $0 != nil && !$1 }
                .asDriver(onErrorJustReturn: false),
            isPurchasing: purchasing.asDriver(),
            errorMessage: error.asSignal(),
            route: Observable.merge(
                input.closeTapped.map { CoinPackageSelectionRoute.close },
                route.asObservable()
            ).asSignal(onErrorSignalWith: .empty())
        )
    }
}

