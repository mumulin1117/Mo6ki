import RxCocoa
import RxSwift

final class IcebreakerSheetViewModel {
    struct Input {
        let anotherTapped: Observable<Void>
        let closeTapped: Observable<Void>
    }

    struct Output {
        let question: Driver<String>
        let close: Signal<Void>
    }

    private let questions = [
        "Si visitáramos tu ciudad, ¿a dónde nos llevarías a comer?",
        "¿Qué pequeño detalle mejoró tu semana?"
    ]
    private let selectedIndex = BehaviorRelay(value: 0)
    private let disposeBag = DisposeBag()

    func transform(input: Input) -> Output {
        input.anotherTapped
            .withLatestFrom(selectedIndex)
            .map { [questions] in ($0 + 1) % questions.count }
            .bind(to: selectedIndex)
            .disposed(by: disposeBag)

        return Output(
            question: selectedIndex
                .map { [questions] in questions[$0] }
                .asDriver(onErrorJustReturn: questions[0]),
            close: input.closeTapped.asSignal(onErrorSignalWith: .empty())
        )
    }
}
