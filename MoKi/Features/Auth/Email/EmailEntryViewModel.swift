import Foundation
import RxCocoa
import RxSwift

enum EmailEntryRoute {
    case verification(email: String, retryAfterSeconds: Int)
}

final class EmailEntryViewModel {
    struct Input {
        let email: Observable<String>
        let continueTapped: Observable<Void>
    }

    struct Output {
        let normalizedEmail: Driver<String>
        let canContinue: Driver<Bool>
        let isLoading: Driver<Bool>
        let errorMessage: Signal<String>
        let route: Signal<EmailEntryRoute>
    }

    private let repository: AuthRepositoryType
    private let loading = BehaviorRelay(value: false)
    private let error = PublishRelay<String>()
    private let route = PublishRelay<EmailEntryRoute>()
    private let disposeBag = DisposeBag()

    init(repository: AuthRepositoryType) { self.repository = repository }

    func transform(input: Input) -> Output {
        let normalized = input.email
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .distinctUntilChanged()
            .share(replay: 1, scope: .whileConnected)
        let valid = normalized.map(Self.isValidEmail).share(replay: 1, scope: .whileConnected)

        input.continueTapped
            .withLatestFrom(Observable.combineLatest(normalized, valid, loading.asObservable()))
            .filter { _, isValid, isLoading in isValid && !isLoading }
            .map(\.0)
            .flatMapLatest { [repository, loading, error] email in
                repository.sendEmailCode(to: email)
                    .do(onSubscribe: { loading.accept(true) }, onDispose: { loading.accept(false) })
                    .map { delivery in (email, delivery.retryAfterSeconds) }
                    .catch { requestError in
                        error.accept(requestError.localizedDescription)
                        return .never()
                    }
            }
            .map { email, retryAfterSeconds in
                EmailEntryRoute.verification(
                    email: email,
                    retryAfterSeconds: retryAfterSeconds
                )
            }
            .bind(to: route)
            .disposed(by: disposeBag)

        return Output(
            normalizedEmail: normalized.asDriver(onErrorJustReturn: ""),
            canContinue: Observable.combineLatest(valid, loading.asObservable()) { $0 && !$1 }
                .asDriver(onErrorJustReturn: false),
            isLoading: loading.asDriver(),
            errorMessage: error.asSignal(),
            route: route.asSignal()
        )
    }

    nonisolated private static func isValidEmail(_ email: String) -> Bool {
        let expression = #"^[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}$"#
        return email.range(of: expression, options: [.regularExpression, .caseInsensitive]) != nil
    }
}
