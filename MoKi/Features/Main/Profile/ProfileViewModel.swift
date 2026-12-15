import Foundation
import RxCocoa
import RxSwift

enum ProfileRoute: Equatable {
    case settings
    case editProfile
    case myDinners
    case coins
    case dinnerPreferences
    case safetyAndSupport
    case aboutMo6ki
}

struct ProfileContent: Equatable {
    let name: String
    let cityName: String?
    let bio: String?
    let avatarURL: URL?
    let interests: [AuthenticatedUserInterest]
    let balanceCoins: Int
}

final class ProfileViewModel {
    enum Action: Equatable {
        case settings
        case editProfile
        case myDinners
        case coins
        case dinnerPreferences
        case safetyAndSupport
        case aboutMo6ki
    }

    struct Input {
        let load: Observable<Void>
        let actionTapped: Observable<Action>
    }

    struct Output {
        let content: Driver<ProfileContent?>
        let isLoading: Driver<Bool>
        let errorMessage: Signal<String>
        let route: Signal<ProfileRoute>
    }

    private let repository: AuthRepositoryType
    private let content = BehaviorRelay<ProfileContent?>(value: nil)
    private let loading = BehaviorRelay(value: false)
    private let error = PublishRelay<String>()
    private let disposeBag = DisposeBag()

    init(repository: AuthRepositoryType) {
        self.repository = repository
    }

    func transform(input: Input) -> Output {
        input.load
            .withLatestFrom(loading.asObservable())
            .filter { !$0 }
            .flatMapLatest { [repository, loading, error] _ in
                repository.currentUser()
                    .map(Optional.some)
                    .do(
                        onSubscribe: { loading.accept(true) },
                        onDispose: { loading.accept(false) }
                    )
                    .catch { requestError in
                        error.accept(requestError.localizedDescription)
                        return .just(nil)
                    }
            }
            .compactMap { $0 }
            .map { user in
                ProfileContent(
                    name: user.name ?? "Tu perfil",
                    cityName: user.cityName,
                    bio: user.bio,
                    avatarURL: user.avatarUrl.flatMap(URL.init(string:)),
                    interests: user.interests,
                    balanceCoins: user.balanceCoins
                )
            }
            .bind(to: content)
            .disposed(by: disposeBag)

        let route = input.actionTapped
            .map { action -> ProfileRoute in
                switch action {
                case .settings: return .settings
                case .editProfile: return .editProfile
                case .myDinners: return .myDinners
                case .coins: return .coins
                case .dinnerPreferences: return .dinnerPreferences
                case .safetyAndSupport: return .safetyAndSupport
                case .aboutMo6ki: return .aboutMo6ki
                }
            }
            .asSignal(onErrorSignalWith: .empty())

        return Output(
            content: content.asDriver(),
            isLoading: loading.asDriver(),
            errorMessage: error.asSignal(),
            route: route
        )
    }
}
