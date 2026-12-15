import Foundation
import RxCocoa
import RxSwift

enum ProfileBasicsRoute {
    case preferences(ProfileBasicsDraft)
}

enum ProfileBasicsValidationTarget {
    case name
    case birthDate
}

private struct ProfileBasicsValidationContext {
    let name: String
    let birthDate: Date?
    let selectedCodes: Set<String>
    let isLoadingInterests: Bool
    let hasInterests: Bool
}

final class ProfileBasicsViewModel {
    struct Input {
        let load: Observable<Void>
        let name: Observable<String>
        let birthDateSelected: Observable<Date>
        let interestTapped: Observable<String>
        let continueTapped: Observable<Void>
    }

    struct Output {
        let interests: Driver<[InterestOption]>
        let selectedCodes: Driver<Set<String>>
        let selectionCount: Driver<String>
        let birthDate: Driver<Date?>
        let birthDateText: Driver<String>
        let canContinue: Driver<Bool>
        let isLoading: Driver<Bool>
        let nameError: Driver<String?>
        let birthDateError: Driver<String?>
        let validationTarget: Signal<ProfileBasicsValidationTarget>
        let errorMessage: Signal<String>
        let route: Signal<ProfileBasicsRoute>
    }

    private let repository: ProfileSetupRepositoryType
    private let interests = BehaviorRelay<[InterestOption]>(value: [])
    private let selectedCodes = BehaviorRelay<Set<String>>(value: [])
    private let birthDate = BehaviorRelay<Date?>(value: nil)
    private let loadingInterests = BehaviorRelay(value: false)
    private let nameError = BehaviorRelay<String?>(value: nil)
    private let birthDateError = BehaviorRelay<String?>(value: nil)
    private let validationTarget = PublishRelay<ProfileBasicsValidationTarget>()
    private let error = PublishRelay<String>()
    private let route = PublishRelay<ProfileBasicsRoute>()
    private let disposeBag = DisposeBag()

    init(repository: ProfileSetupRepositoryType) {
        self.repository = repository
    }

    func transform(input: Input) -> Output {
        let normalizedName = input.name
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .distinctUntilChanged()
            .share(replay: 1, scope: .whileConnected)
        normalizedName
            .filter { (1...50).contains($0.count) }
            .map { _ in nil }
            .bind(to: nameError)
            .disposed(by: disposeBag)
        input.birthDateSelected
            .map(Optional.some)
            .bind(to: birthDate)
            .disposed(by: disposeBag)
        input.birthDateSelected
            .filter(Self.isAtLeast18)
            .map { _ in nil }
            .bind(to: birthDateError)
            .disposed(by: disposeBag)

        input.load
            .withLatestFrom(loadingInterests.asObservable())
            .filter { !$0 }
            .flatMapLatest { [repository, loadingInterests, error] _ in
                repository.interests()
                    .do(
                        onSubscribe: { loadingInterests.accept(true) },
                        onDispose: { loadingInterests.accept(false) }
                    )
                    .catch { requestError in
                        error.accept(requestError.localizedDescription)
                        return .never()
                    }
            }
            .bind(to: interests)
            .disposed(by: disposeBag)

        input.interestTapped
            .withLatestFrom(selectedCodes.asObservable()) { ($0, $1) }
            .map { [error] code, selected -> Set<String> in
                var updated = selected
                if updated.contains(code) {
                    updated.remove(code)
                } else if updated.count < 5 {
                    updated.insert(code)
                } else {
                    error.accept("Elige hasta 5 intereses.")
                }
                return updated
            }
            .bind(to: selectedCodes)
            .disposed(by: disposeBag)

        let validName = normalizedName.map { (1...50).contains($0.count) }
        let validBirthDate = birthDate.map { date in
            guard let date else { return false }
            return Self.isAtLeast18(date)
        }
        let canContinue = Observable.combineLatest(
            validName,
            validBirthDate,
            loadingInterests.asObservable(),
            interests.asObservable()
        ) { nameIsValid, dateIsValid, loading, interestOptions in
            nameIsValid && dateIsValid && !loading && !interestOptions.isEmpty
        }
        .distinctUntilChanged()
        .share(replay: 1, scope: .whileConnected)

        let validationContext = Observable.combineLatest(
            normalizedName,
            birthDate.asObservable(),
            selectedCodes.asObservable(),
            loadingInterests.asObservable(),
            interests.asObservable()
        ) { name, birthDate, selectedCodes, isLoading, interests in
            ProfileBasicsValidationContext(
                name: name,
                birthDate: birthDate,
                selectedCodes: selectedCodes,
                isLoadingInterests: isLoading,
                hasInterests: !interests.isEmpty
            )
        }
        input.continueTapped
            .withLatestFrom(validationContext)
            .subscribe(with: self, onNext: { owner, context in
                owner.validateAndContinue(context)
            })
            .disposed(by: disposeBag)

        return Output(
            interests: interests.asDriver(),
            selectedCodes: selectedCodes.asDriver(),
            selectionCount: selectedCodes
                .map { "\($0.count)/5" }
                .asDriver(onErrorJustReturn: "0/5"),
            birthDate: birthDate.asDriver(),
            birthDateText: birthDate
                .map { date in date.map(Self.dateFormatter.string) ?? "Selecciona tu fecha de nacimiento" }
                .asDriver(onErrorJustReturn: "Selecciona tu fecha de nacimiento"),
            canContinue: canContinue.asDriver(onErrorJustReturn: false),
            isLoading: loadingInterests.asDriver(),
            nameError: nameError.asDriver(),
            birthDateError: birthDateError.asDriver(),
            validationTarget: validationTarget.asSignal(),
            errorMessage: error.asSignal(),
            route: route.asSignal()
        )
    }

    private func validateAndContinue(_ context: ProfileBasicsValidationContext) {
        let currentNameError: String?
        if context.name.isEmpty {
            currentNameError = "Ingresa tu nombre para mostrar."
        } else if context.name.count > 50 {
            currentNameError = "El nombre para mostrar debe tener 50 caracteres o menos."
        } else {
            currentNameError = nil
        }

        let currentBirthDateError: String?
        if let birthDate = context.birthDate {
            currentBirthDateError = Self.isAtLeast18(birthDate) ? nil : "Debes tener 18 años o más."
        } else {
            currentBirthDateError = "Selecciona tu fecha de nacimiento."
        }
        nameError.accept(currentNameError)
        birthDateError.accept(currentBirthDateError)

        if currentNameError != nil {
            validationTarget.accept(.name)
            return
        }
        if currentBirthDateError != nil {
            validationTarget.accept(.birthDate)
            return
        }
        guard !context.isLoadingInterests, context.hasInterests else {
            error.accept("Los intereses todavía se están cargando. Inténtalo de nuevo.")
            return
        }
        guard let birthDate = context.birthDate else { return }
        route.accept(
            .preferences(
                ProfileBasicsDraft(
                    name: context.name,
                    birthDate: birthDate,
                    interestCodes: context.selectedCodes.sorted()
                )
            )
        )
    }

    nonisolated private static func isAtLeast18(_ birthDate: Date) -> Bool {
        guard let latestAllowedDate = Calendar.current.date(
            byAdding: .year,
            value: -18,
            to: Date()
        ) else { return false }
        return birthDate <= latestAllowedDate
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        formatter.timeStyle = .none
        return formatter
    }()
}
