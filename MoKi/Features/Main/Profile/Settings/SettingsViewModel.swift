import Foundation
import RxCocoa
import RxSwift

enum SettingsRoute: Equatable {
    case blockedPeople
    case document(SettingsDocument)
    case contactSupport
    case signOutConfirmation
    case deleteAccountConfirmation
}

enum SettingsDocument: String, Equatable {
    case privacy = "Privacidad"
    case terms = "Términos"
    case communityGuidelines = "Normas de la comunidad"

    var remoteURL: URL? {
        switch self {
        case .privacy:
            return AppEnvironment.privacyPolicyURL
        case .terms:
            return AppEnvironment.termsOfUseURL
        case .communityGuidelines:
            return nil
        }
    }
}

final class SettingsViewModel {
    enum Action: Equatable {
        case blockedPeople
        case privacy
        case terms
        case communityGuidelines
        case contactSupport
        case signOut
        case deleteAccount
    }

    struct Input { let actionTapped: Observable<Action> }
    struct Output {
        let blockedCountText: Driver<String>
        let route: Signal<SettingsRoute>
    }

    private let store: SettingsLocalStoring

    init(store: SettingsLocalStoring) { self.store = store }

    func transform(input: Input) -> Output {
        let route = input.actionTapped.map { action -> SettingsRoute in
            switch action {
            case .blockedPeople: return .blockedPeople
            case .privacy: return .document(.privacy)
            case .terms: return .document(.terms)
            case .communityGuidelines: return .document(.communityGuidelines)
            case .contactSupport: return .contactSupport
            case .signOut: return .signOutConfirmation
            case .deleteAccount: return .deleteAccountConfirmation
            }
        }
        return Output(
            blockedCountText: store.blockedPeople
                .map { "\($0.count) bloqueadas" },
            route: route.asSignal(onErrorSignalWith: .empty())
        )
    }
}

enum SafetySupportRoute: Equatable { case contactSupport, savedRequests }

final class SafetySupportViewModel {
    struct Input {
        let contactSupportTapped: Observable<Void>
        let savedRequestsTapped: Observable<Void>
    }
    struct Output { let route: Signal<SafetySupportRoute> }

    func transform(input: Input) -> Output {
        Output(route: Observable.merge(
            input.contactSupportTapped.map { .contactSupport },
            input.savedRequestsTapped.map { .savedRequests }
        ).asSignal(onErrorSignalWith: .empty()))
    }
}

final class SavedRequestsViewModel {
    struct Input {}
    struct Output { let requests: Driver<[SavedRequest]> }
    private let store: SettingsLocalStoring
    init(store: SettingsLocalStoring) { self.store = store }
    func transform(input: Input) -> Output { Output(requests: store.savedRequests) }
}

final class BlockedPeopleViewModel {
    struct Input { let unblockTapped: Observable<Int> }
    struct Output {
        let people: Driver<[BlockedPerson]>
        let errorMessage: Signal<String>
    }
    private let store: SettingsLocalStoring
    private let repository: FriendsRepositoryType
    private let error = PublishRelay<String>()
    private let disposeBag = DisposeBag()

    init(store: SettingsLocalStoring, repository: FriendsRepositoryType) {
        self.store = store
        self.repository = repository
    }

    func transform(input: Input) -> Output {
        input.unblockTapped
            .flatMapLatest { [repository, error] personID in
                repository.unblockUser(businessID: personID)
                    .andThen(Observable.just(personID))
                    .catch { requestError in
                        error.accept(requestError.localizedDescription)
                        return .empty()
                    }
            }
            .subscribe(with: self, onNext: { owner, personID in
                owner.store.unblock(personID: personID)
            })
            .disposed(by: disposeBag)
        return Output(people: store.blockedPeople, errorMessage: error.asSignal())
    }
}

enum ContactSupportRoute: Equatable { case close, saved }

final class ContactSupportViewModel {
    struct Input {
        let text: Observable<String>
        let saveTapped: Observable<Void>
        let closeTapped: Observable<Void>
    }
    struct Output {
        let isSaveEnabled: Driver<Bool>
        let route: Signal<ContactSupportRoute>
    }
    private let store: SettingsLocalStoring
    init(store: SettingsLocalStoring) { self.store = store }

    func transform(input: Input) -> Output {
        let normalizedText = input.text
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .share(replay: 1)
        let saved = input.saveTapped
            .withLatestFrom(normalizedText)
            .filter { !$0.isEmpty }
            .do(onNext: { [store] in store.saveSupportRequest(message: $0) })
            .map { _ in ContactSupportRoute.saved }
        return Output(
            isSaveEnabled: normalizedText.map { !$0.isEmpty }.asDriver(onErrorJustReturn: false),
            route: Observable.merge(
                input.closeTapped.map { .close },
                saved
            ).asSignal(onErrorSignalWith: .empty())
        )
    }
}

enum ReportConcernRoute: Equatable { case close, saved }

final class ReportConcernViewModel {
    enum Category: String, CaseIterable, Equatable {
        case inappropriate = "Contenido inapropiado"
        case harassment = "Acoso o presión"
        case scam = "Perfil falso o fraude"
        case other = "Otro problema"

        var code: String {
            switch self {
            case .inappropriate: return "inappropriate"
            case .harassment: return "harassment"
            case .scam: return "scam"
            case .other: return "other"
            }
        }
    }
    struct Input {
        let category: Observable<Category>
        let details: Observable<String>
        let saveTapped: Observable<Void>
        let closeTapped: Observable<Void>
    }
    struct Output {
        let selectedCategory: Driver<Category>
        let promptText: Driver<String>
        let showsClassification: Driver<Bool>
        let noticeText: Driver<String>
        let isSubmitting: Driver<Bool>
        let errorMessage: Signal<String>
        let route: Signal<ReportConcernRoute>
    }
    private enum Destination {
        case plan(UUID, DiscoverRepositoryType)
        case user(Int, FriendsRepositoryType)
    }
    private let destination: Destination
    private let submitting = BehaviorRelay(value: false)
    private let error = PublishRelay<String>()

    init(planID: UUID, repository: DiscoverRepositoryType) {
        destination = .plan(planID, repository)
    }

    init(userBusinessID: Int, repository: FriendsRepositoryType) {
        destination = .user(userBusinessID, repository)
    }

    func transform(input: Input) -> Output {
        let selected = input.category.startWith(.inappropriate).share(replay: 1)
        let details = input.details
            .startWith("")
            .map { value -> String? in
                let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines)
                return normalized.isEmpty ? nil : normalized
            }
        let saved = input.saveTapped
            .withLatestFrom(submitting.asObservable())
            .filter { !$0 }
            .withLatestFrom(Observable.combineLatest(selected, details))
            .flatMapFirst {
                [destination, submitting, error] category, details
                -> Observable<ReportConcernRoute> in
                let request: Completable
                switch destination {
                case let .plan(planID, repository):
                    request = repository.reportPlan(
                        id: planID,
                        category: category.code,
                        details: details
                    )
                case let .user(businessID, repository):
                    request = repository.reportUser(
                        businessID: businessID,
                        category: category.code,
                        details: details
                    )
                }
                return request
                    .andThen(Observable.just(ReportConcernRoute.saved))
                    .do(
                        onSubscribe: { submitting.accept(true) },
                        onDispose: { submitting.accept(false) }
                    )
                    .catch { requestError in
                        error.accept(requestError.localizedDescription)
                        return .empty()
                    }
            }
        let prompt: String
        let showsClassification: Bool
        let notice: String
        switch destination {
        case .plan:
            prompt = "¿Qué quieres que revisemos?"
            showsClassification = true
            notice = "Esta denuncia se enviará a la cola de moderación para su revisión."
        case .user:
            prompt = "¿Qué quieres que revisemos?"
            showsClassification = true
            notice = "Esta denuncia de perfil se enviará a revisión de moderación."
        }
        return Output(
            selectedCategory: selected.asDriver(onErrorJustReturn: .inappropriate),
            promptText: .just(prompt),
            showsClassification: .just(showsClassification),
            noticeText: .just(notice),
            isSubmitting: submitting.asDriver(),
            errorMessage: error.asSignal(),
            route: Observable.merge(input.closeTapped.map { .close }, saved)
                .asSignal(onErrorSignalWith: .empty())
        )
    }
}

enum AccountConfirmationKind { case signOut, deleteAccount }

enum AccountConfirmationRoute: Equatable { case close, completed }

final class AccountConfirmationViewModel {
    struct Input {
        let closeTapped: Observable<Void>
        let confirmTapped: Observable<Void>
    }
    struct Output {
        let isLoading: Driver<Bool>
        let errorMessage: Signal<String>
        let route: Signal<AccountConfirmationRoute>
    }
    let kind: AccountConfirmationKind
    private let repository: AuthRepositoryType
    private let tokenStore: AuthTokenStoring
    private let settingsStore: SettingsLocalStoring
    private let loading = BehaviorRelay(value: false)
    private let error = PublishRelay<String>()

    init(
        kind: AccountConfirmationKind,
        repository: AuthRepositoryType,
        tokenStore: AuthTokenStoring,
        settingsStore: SettingsLocalStoring
    ) {
        self.kind = kind
        self.repository = repository
        self.tokenStore = tokenStore
        self.settingsStore = settingsStore
    }

    func transform(input: Input) -> Output {
        let completed = input.confirmTapped
            .withLatestFrom(loading.asObservable())
            .filter { !$0 }
            .flatMapLatest {
                [repository, tokenStore, loading, error, kind] _ -> Observable<Void> in
                guard tokenStore.isAuthenticated else { return .just(()) }
                let request: Completable
                switch kind {
                case .signOut:
                    request = repository.logout()
                        .catch { _ in .empty() }
                case .deleteAccount:
                    request = repository.deleteAccount()
                }
                return request
                    .andThen(Observable.just(()))
                    .do(onSubscribe: { loading.accept(true) }, onDispose: { loading.accept(false) })
                    .catch { requestError in
                        if case .signOut = kind { return .just(()) }
                        if let networkError = requestError as? NetworkError,
                           case let .server(statusCode, _) = networkError,
                           statusCode == 401 { return .just(()) }
                        error.accept(requestError.localizedDescription)
                        return .empty()
                    }
            }
            .do(onNext: { [tokenStore, settingsStore, kind] in
                tokenStore.clear()
                if case .deleteAccount = kind { settingsStore.clearAll() }
            })
            .map { AccountConfirmationRoute.completed }
        return Output(
            isLoading: loading.asDriver(),
            errorMessage: error.asSignal(),
            route: Observable.merge(input.closeTapped.map { .close }, completed)
                .asSignal(onErrorSignalWith: .empty())
        )
    }
}
