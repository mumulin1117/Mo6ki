import Foundation
import RxCocoa
import RxSwift

enum WelcomeRoute {
    case accountConsent
    case document(SettingsDocument)
    case authenticated
    case profileSetup
}

final class WelcomeViewModel {
    struct Input {
        let agreementTapped: Observable<Void>
        let documentTapped: Observable<SettingsDocument>
        let emailTapped: Observable<Void>
        let appleAuthorization: Observable<AppleAuthorizationInput>
        let appleAuthorizationError: Observable<Error>
    }

    struct Output {
        let isAgreed: Driver<Bool>
        let route: Signal<WelcomeRoute>
        let canSignIn: Driver<Bool>
        let errorMessage: Signal<String>
    }

    private let agreed = BehaviorRelay(value: false)
    private let disposeBag = DisposeBag()

    private let repository: AuthRepositoryType
    private let tokenStore: AuthTokenStoring
    private let tokenDecoder: AppleIdentityTokenDecoding
    private let signingIn = BehaviorRelay(value: false)
    private let error = PublishRelay<String>()

    init(
        repository: AuthRepositoryType,
        tokenStore: AuthTokenStoring,
        tokenDecoder: AppleIdentityTokenDecoding
    ) {
        self.repository = repository
        self.tokenStore = tokenStore
        self.tokenDecoder = tokenDecoder
    }

    func transform(input: Input) -> Output {
        input.agreementTapped
            .withLatestFrom(agreed.asObservable())
            .map(!)
            .bind(to: agreed)
            .disposed(by: disposeBag)

        let accountConsent = input.emailTapped
            .withLatestFrom(agreed.asObservable())
            .filter { $0 }
            .map { _ in WelcomeRoute.accountConsent }

        input.appleAuthorizationError
            .compactMap { error in
                let nsError = error as NSError
                guard nsError.domain != "com.apple.AuthenticationServices.AuthorizationError"
                    || nsError.code != 1001
                else { return nil }
                return error.localizedDescription
            }
            .bind(to: error)
            .disposed(by: disposeBag)

        let appleRoute = input.appleAuthorization
            .withLatestFrom(agreed.asObservable()) { ($0, $1) }
            .filter(\.1)
            .map(\.0)
            .flatMapLatest { [repository, tokenDecoder, signingIn, error] input -> Observable<EmailSession> in
                let submission: AppleLoginSubmission
                do {
                    submission = try tokenDecoder.decode(input)
                } catch let decodeError {
                    error.accept(decodeError.localizedDescription)
                    return .empty()
                }
                return repository.loginWithApple(submission)
                    .asObservable()
                    .do(
                        onSubscribe: { signingIn.accept(true) },
                        onDispose: { signingIn.accept(false) }
                    )
                    .catch { requestError in
                        error.accept(requestError.localizedDescription)
                        return .never()
                    }
            }
            .compactMap { [tokenStore, error] session -> WelcomeRoute? in
                tokenStore.save(session.token)
                guard tokenStore.token == session.token else {
                    error.accept("No se pudo guardar la sesión. Inténtalo de nuevo.")
                    return nil
                }
                return session.user.profileCompleted ? .authenticated : .profileSetup
            }

        let route = Observable.merge(
            accountConsent,
            input.documentTapped.map(WelcomeRoute.document),
            appleRoute
        )
            .asSignal(onErrorSignalWith: .empty())

        return Output(
            isAgreed: agreed.asDriver(),
            route: route,
            canSignIn: Observable.combineLatest(
                agreed.asObservable(),
                signingIn.asObservable()
            ) { $0 && !$1 }
            .asDriver(onErrorJustReturn: false),
            errorMessage: error.asSignal()
        )
    }
}
