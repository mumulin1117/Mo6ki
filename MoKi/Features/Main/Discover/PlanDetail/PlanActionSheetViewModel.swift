import RxCocoa
import RxSwift

enum PlanActionSheetRoute {
    case cancel
    case confirmed(PlanDetailConfirmedAction)
}

final class PlanActionSheetViewModel {
    struct Input {
        let closeTapped: Observable<Void>
        let secondaryTapped: Observable<Void>
        let confirmTapped: Observable<Void>
    }

    struct Output {
        let content: Driver<PlanDetailConfirmationContent>
        let route: Signal<PlanActionSheetRoute>
    }

    private let content: PlanDetailConfirmationContent

    init(content: PlanDetailConfirmationContent) {
        self.content = content
    }

    func transform(input: Input) -> Output {
        let dismiss = Observable.merge(input.closeTapped, input.secondaryTapped)
            .map { PlanActionSheetRoute.cancel }
        let confirm = input.confirmTapped
            .map { [content] in PlanActionSheetRoute.confirmed(content.action) }
        return Output(
            content: .just(content),
            route: Observable.merge(dismiss, confirm).asSignal(onErrorSignalWith: .empty())
        )
    }
}
