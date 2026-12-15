import Foundation
import RxCocoa
import RxSwift

enum VerificationRoute { case authenticated, profileSetup, changeEmail }

final class VerificationViewModel {
    struct Input {
        let code: Observable<String>
        let verifyTapped: Observable<Void>
        let resendTapped: Observable<Void>
        let changeEmailTapped: Observable<Void>
    }

    struct Output {
        let normalizedCode: Driver<String>
        let canVerify: Driver<Bool>
        let canResend: Driver<Bool>
        let resendTitle: Driver<String>
        let errorMessage: Signal<String>
        let route: Signal<VerificationRoute>
    }

    private let email: String
    private let repository: AuthRepositoryType
    private let tokenStore: AuthTokenStoring
    private let scheduler: any SchedulerType
    private let verifying = BehaviorRelay(value: false)
    private let resending = BehaviorRelay(value: false)
    private let countdownStart: BehaviorRelay<Int>
    private let error = PublishRelay<String>()
    private let route = PublishRelay<VerificationRoute>()
    private let disposeBag = DisposeBag()

    init(
        email: String,
        initialRetryAfterSeconds: Int,
        repository: AuthRepositoryType,
        tokenStore: AuthTokenStoring,
        scheduler: any SchedulerType
    ) {
        self.email = email
        self.repository = repository
        self.tokenStore = tokenStore
        self.scheduler = scheduler
        countdownStart = BehaviorRelay(value: max(0, initialRetryAfterSeconds))
    }

    func transform(input: Input) -> Output {
        let code = input.code
            .map { String($0.filter(\.isNumber).prefix(6)) }
            .distinctUntilChanged()
            .share(replay: 1, scope: .whileConnected)
        let valid = code.map { $0.count == 6 }.share(replay: 1, scope: .whileConnected)
        let remainingSeconds = countdownStart
            .flatMapLatest { [scheduler] startingValue -> Observable<Int> in
                guard startingValue > 0 else { return .just(0) }
                return Observable<Int>.interval(.seconds(1), scheduler: scheduler)
                    .map { max(0, startingValue - $0 - 1) }
                    .startWith(startingValue)
                    .take(while: { $0 > 0 }, behavior: .inclusive)
            }
            .distinctUntilChanged()
            .share(replay: 1, scope: .whileConnected)

        input.verifyTapped
            .withLatestFrom(Observable.combineLatest(code, valid, verifying.asObservable()))
            .filter { _, isValid, isLoading in isValid && !isLoading }
            .map(\.0)
            .flatMapLatest { [email, repository, verifying, error] code in
                repository.login(email: email, code: code)
                    .do(onSubscribe: { verifying.accept(true) }, onDispose: { verifying.accept(false) })
                    .catch { requestError in
                        error.accept(requestError.localizedDescription)
                        return .never()
                    }
            }
            .flatMap { [tokenStore, error] session -> Observable<VerificationRoute> in
                tokenStore.save(session.token)
                guard tokenStore.token == session.token else {
                    error.accept("No se pudo guardar la sesión. Inténtalo de nuevo.")
                    return .empty()
                }
                return .just(
                    session.user.profileCompleted ? .authenticated : .profileSetup
                )
            }
            .bind(to: route)
            .disposed(by: disposeBag)

        input.resendTapped
            .withLatestFrom(Observable.combineLatest(remainingSeconds, resending.asObservable()))
            .filter { remainingSeconds, isLoading in remainingSeconds == 0 && !isLoading }
            .flatMapLatest { [email, repository, resending, error] _ in
                repository.sendEmailCode(to: email)
                    .do(onSubscribe: { resending.accept(true) }, onDispose: { resending.accept(false) })
                    .catch { requestError in
                        error.accept(requestError.localizedDescription)
                        return .never()
                    }
            }
            .map(\.retryAfterSeconds)
            .bind(to: countdownStart)
            .disposed(by: disposeBag)

        input.changeEmailTapped
            .map { VerificationRoute.changeEmail }
            .bind(to: route)
            .disposed(by: disposeBag)

        return Output(
            normalizedCode: code.asDriver(onErrorJustReturn: ""),
            canVerify: Observable.combineLatest(valid, verifying.asObservable()) { $0 && !$1 }
                .asDriver(onErrorJustReturn: false),
            canResend: Observable.combineLatest(remainingSeconds, resending.asObservable()) {
                $0 == 0 && !$1
            }
            .distinctUntilChanged()
            .asDriver(onErrorJustReturn: false),
            resendTitle: remainingSeconds
                .map { $0 > 0 ? "Reenviar código en \($0) s" : "Reenviar código" }
                .asDriver(onErrorJustReturn: "Reenviar código"),
            errorMessage: error.asSignal(),
            route: route.asSignal()
        )
    }
}
