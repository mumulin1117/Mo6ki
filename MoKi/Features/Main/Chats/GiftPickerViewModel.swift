import Foundation
import RxCocoa
import RxSwift

enum GiftPickerRoute: Equatable {
    case close
    case confirm(gift: VirtualGift, balanceCoins: Int)
}

struct GiftPickerContent: Equatable {
    let recipientName: String
    let balanceCoins: Int
    let gifts: [VirtualGift]
    let selectedGiftID: Int?
}

final class GiftPickerViewModel {
    struct Input {
        let load: Observable<Void>
        let closeTapped: Observable<Void>
        let giftTapped: Observable<VirtualGift>
        let continueTapped: Observable<Void>
    }

    struct Output {
        let content: Driver<GiftPickerContent>
        let isContinueEnabled: Driver<Bool>
        let errorMessage: Signal<String>
        let route: Signal<GiftPickerRoute>
    }

    let context: ChatDetailContext
    private let repository: GiftRepositoryType
    private let disposeBag = DisposeBag()

    init(context: ChatDetailContext, repository: GiftRepositoryType) {
        self.context = context
        self.repository = repository
    }

    func transform(input: Input) -> Output {
        let catalog = BehaviorRelay<GiftCatalog?>(value: nil)
        let selectedGift = BehaviorRelay<VirtualGift?>(value: nil)
        let errorMessage = PublishRelay<String>()

        input.load
            .flatMapLatest { [repository] _ in
                repository.loadCatalog()
                    .asObservable()
                    .catch { error in
                        errorMessage.accept(error.localizedDescription)
                        return .empty()
                    }
            }
            .subscribe(onNext: { value in
                catalog.accept(value)
                selectedGift.accept(value.gifts.first)
            })
            .disposed(by: disposeBag)

        input.giftTapped
            .bind(to: selectedGift)
            .disposed(by: disposeBag)

        let content = Observable.combineLatest(catalog.compactMap { $0 }, selectedGift)
            .map { [context] catalog, selectedGift in
                GiftPickerContent(
                    recipientName: context.subject.name,
                    balanceCoins: catalog.balanceCoins,
                    gifts: catalog.gifts,
                    selectedGiftID: selectedGift?.id
                )
            }
            .asDriver(onErrorDriveWith: .empty())

        let confirmRoute = input.continueTapped
            .withLatestFrom(Observable.combineLatest(selectedGift.compactMap { $0 }, catalog.compactMap { $0 }))
            .map { gift, catalog in
                GiftPickerRoute.confirm(gift: gift, balanceCoins: catalog.balanceCoins)
            }

        return Output(
            content: content,
            isContinueEnabled: selectedGift.map { $0 != nil }.asDriver(onErrorJustReturn: false),
            errorMessage: errorMessage.asSignal(),
            route: Observable.merge(
                input.closeTapped.map { GiftPickerRoute.close },
                confirmRoute
            )
            .asSignal(onErrorSignalWith: .empty())
        )
    }
}
