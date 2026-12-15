import RxCocoa
import RxSwift

enum AccountConsentRoute {
    case emailEntry
    case document(SettingsDocument)
}

final class AccountConsentViewModel {
    struct Input {
        let agreementTapped: Observable<Void>
        let documentTapped: Observable<SettingsDocument>
        let createAccountTapped: Observable<Void>
    }

    struct Output {
        let isAgreed: Driver<Bool>
        let route: Signal<AccountConsentRoute>
    }

    private let agreed = BehaviorRelay(value: false)
    private let disposeBag = DisposeBag()

    func transform(input: Input) -> Output {
        input.agreementTapped
            .withLatestFrom(agreed.asObservable())
            .map(!)
            .bind(to: agreed)
            .disposed(by: disposeBag)

        let emailEntry = input.createAccountTapped
            .withLatestFrom(agreed.asObservable())
            .filter { $0 }
            .map { _ in AccountConsentRoute.emailEntry }
        let route = Observable.merge(
            emailEntry,
            input.documentTapped.map(AccountConsentRoute.document)
        )
            .asSignal(onErrorSignalWith: .empty())

        return Output(
            isAgreed: agreed.asDriver(),
            route: route
        )
    }
}
