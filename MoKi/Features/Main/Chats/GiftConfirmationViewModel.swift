import Foundation
import RxCocoa
import RxSwift

enum GiftConfirmationRoute: Equatable {
    case close
    case chooseAnother
    case sent
}

struct GiftConfirmationContent: Equatable {
    let gift: VirtualGift
    let recipientName: String
    let balanceCoins: Int

    var balanceAfterSending: Int { balanceCoins - gift.priceCoins }
    var canAfford: Bool { balanceAfterSending >= 0 }
}

final class GiftConfirmationViewModel {
    struct Input {
        let closeTapped: Observable<Void>
        let chooseAnotherTapped: Observable<Void>
        let confirmTapped: Observable<Void>
    }

    struct Output {
        let content: Driver<GiftConfirmationContent>
        let isSending: Driver<Bool>
        let isConfirmEnabled: Driver<Bool>
        let errorMessage: Signal<String>
        let route: Signal<GiftConfirmationRoute>
    }

    let context: ChatDetailContext
    private let contentValue: GiftConfirmationContent
    private let repository: ChatRepositoryType
    private let disposeBag = DisposeBag()

    init(
        context: ChatDetailContext,
        gift: VirtualGift,
        balanceCoins: Int,
        repository: ChatRepositoryType
    ) {
        self.context = context
        contentValue = GiftConfirmationContent(
            gift: gift,
            recipientName: context.subject.name,
            balanceCoins: balanceCoins
        )
        self.repository = repository
    }

    func transform(input: Input) -> Output {
        let isSending = BehaviorRelay(value: false)
        let errorMessage = PublishRelay<String>()
        let sent = PublishRelay<Void>()

        input.confirmTapped
            .filter { [contentValue] in contentValue.canAfford }
            .filter { !isSending.value }
            .do(onNext: { isSending.accept(true) })
            .flatMapLatest { [repository, context, contentValue] _ in
                repository.sendGift(
                    clientMessageID: UUID(),
                    conversationID: context.conversationID,
                    recipientBusinessID: context.conversationID == nil
                        ? context.subject.businessID
                        : nil,
                    giftID: contentValue.gift.id
                )
                .asObservable()
                .map { _ in () }
                .catch { error in
                    isSending.accept(false)
                    errorMessage.accept(error.localizedDescription)
                    return .empty()
                }
            }
            .bind(to: sent)
            .disposed(by: disposeBag)

        let confirmEnabled = isSending
            .map { [contentValue] in !$0 && contentValue.canAfford }
            .asDriver(onErrorJustReturn: false)

        return Output(
            content: .just(contentValue),
            isSending: isSending.asDriver(),
            isConfirmEnabled: confirmEnabled,
            errorMessage: errorMessage.asSignal(),
            route: Observable.merge(
                input.closeTapped.map { GiftConfirmationRoute.close },
                input.chooseAnotherTapped.map { GiftConfirmationRoute.chooseAnother },
                sent.map { GiftConfirmationRoute.sent }
            )
            .asSignal(onErrorSignalWith: .empty())
        )
    }
}
