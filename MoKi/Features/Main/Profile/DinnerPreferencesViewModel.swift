import Foundation
import RxCocoa
import RxSwift

enum DinnerPreferencesRoute {
    case saved
}

private struct DinnerPreferencesSelection {
    let mealPriceCode: String?
    let dietaryCode: String?
    let foodRestrictionCodes: Set<String>
    let languageCodes: Set<String>
    let interestCodes: Set<String>
    let socialCode: String?
}

private struct DinnerPreferencesSaveContext {
    let selection: DinnerPreferencesSelection
    let notes: String
    let canSave: Bool
}

final class DinnerPreferencesViewModel {
    struct Input {
        let load: Observable<Void>
        let mealPriceTapped: Observable<String>
        let dietaryTapped: Observable<String>
        let foodRestrictionTapped: Observable<String>
        let languageTapped: Observable<String>
        let interestTapped: Observable<String>
        let socialTapped: Observable<String>
        let notes: Observable<String>
        let saveTapped: Observable<Void>
    }

    struct Output {
        let catalog: Driver<ProfilePreferenceCatalog?>
        let interests: Driver<[InterestOption]>
        let selectedMealPriceCode: Driver<String?>
        let selectedDietaryCode: Driver<String?>
        let selectedFoodRestrictionCodes: Driver<Set<String>>
        let selectedLanguageCodes: Driver<Set<String>>
        let selectedInterestCodes: Driver<Set<String>>
        let selectedSocialCode: Driver<String?>
        let initialNotes: Signal<String>
        let notesCountText: Driver<String>
        let interestCountText: Driver<String>
        let canSave: Driver<Bool>
        let isLoading: Driver<Bool>
        let isSaving: Driver<Bool>
        let errorMessage: Signal<String>
        let route: Signal<DinnerPreferencesRoute>
    }

    private let repository: ProfileSetupRepositoryType
    private let catalog = BehaviorRelay<ProfilePreferenceCatalog?>(value: nil)
    private let interests = BehaviorRelay<[InterestOption]>(value: [])
    private let selectedMealPriceCode = BehaviorRelay<String?>(value: nil)
    private let selectedDietaryCode = BehaviorRelay<String?>(value: nil)
    private let selectedFoodRestrictionCodes = BehaviorRelay<Set<String>>(value: [])
    private let selectedLanguageCodes = BehaviorRelay<Set<String>>(value: [])
    private let selectedInterestCodes = BehaviorRelay<Set<String>>(value: [])
    private let selectedSocialCode = BehaviorRelay<String?>(value: nil)
    private let currentNotes = BehaviorRelay(value: "")
    private let initialNotes = PublishRelay<String>()
    private let loading = BehaviorRelay(value: false)
    private let saving = BehaviorRelay(value: false)
    private let error = PublishRelay<String>()
    private let route = PublishRelay<DinnerPreferencesRoute>()
    private let disposeBag = DisposeBag()

    init(repository: ProfileSetupRepositoryType) {
        self.repository = repository
    }

    func transform(input: Input) -> Output {
        input.notes
            .distinctUntilChanged()
            .bind(to: currentNotes)
            .disposed(by: disposeBag)

        input.load
            .withLatestFrom(loading.asObservable())
            .filter { !$0 }
            .flatMapLatest { [repository, loading, error] _ in
                Single.zip(
                    repository.preferenceCatalog(),
                    repository.currentPreferences(),
                    repository.interests()
                )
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
            .subscribe(with: self, onNext: { owner, result in
                let preferences = result.1
                owner.catalog.accept(result.0)
                owner.interests.accept(result.2)
                owner.selectedMealPriceCode.accept(preferences.mealPriceCode)
                owner.selectedDietaryCode.accept(preferences.dietaryCode)
                owner.selectedFoodRestrictionCodes.accept(Set(preferences.foodRestrictionCodes))
                owner.selectedLanguageCodes.accept(Set(preferences.languageCodes))
                owner.selectedInterestCodes.accept(Set(preferences.interestCodes))
                owner.selectedSocialCode.accept(preferences.socialCode)
                let notes = preferences.foodRestrictionNotes ?? ""
                owner.currentNotes.accept(notes)
                owner.initialNotes.accept(notes)
            })
            .disposed(by: disposeBag)

        input.mealPriceTapped.bind(to: selectedMealPriceCode).disposed(by: disposeBag)
        input.dietaryTapped.bind(to: selectedDietaryCode).disposed(by: disposeBag)
        input.socialTapped.bind(to: selectedSocialCode).disposed(by: disposeBag)
        bindToggle(input.foodRestrictionTapped, to: selectedFoodRestrictionCodes)
        bindLanguageToggle(input.languageTapped)
        bindInterestToggle(input.interestTapped)

        let selection = Observable.combineLatest(
            selectedMealPriceCode.asObservable(),
            selectedDietaryCode.asObservable(),
            selectedFoodRestrictionCodes.asObservable(),
            selectedLanguageCodes.asObservable(),
            selectedInterestCodes.asObservable(),
            selectedSocialCode.asObservable()
        ) { mealPrice, dietary, restrictions, languages, interests, social in
            DinnerPreferencesSelection(
                mealPriceCode: mealPrice,
                dietaryCode: dietary,
                foodRestrictionCodes: restrictions,
                languageCodes: languages,
                interestCodes: interests,
                socialCode: social
            )
        }
        .share(replay: 1, scope: .whileConnected)

        let canSave = Observable.combineLatest(
            catalog.map { $0 != nil },
            selection,
            currentNotes.map(\.count),
            loading.asObservable(),
            saving.asObservable()
        ) { hasCatalog, selection, notesCount, isLoading, isSaving in
            hasCatalog
                && selection.mealPriceCode != nil
                && selection.dietaryCode != nil
                && !selection.languageCodes.isEmpty
                && selection.interestCodes.count <= 5
                && selection.socialCode != nil
                && notesCount <= 300
                && !isLoading
                && !isSaving
        }
        .distinctUntilChanged()
        .share(replay: 1, scope: .whileConnected)

        let saveContext = Observable.combineLatest(
            selection,
            currentNotes.asObservable(),
            canSave
        ) { DinnerPreferencesSaveContext(selection: $0, notes: $1, canSave: $2) }

        input.saveTapped
            .withLatestFrom(saveContext)
            .filter(\.canSave)
            .compactMap { context -> ProfilePreferencesUpdateSubmission? in
                guard
                    let mealPriceCode = context.selection.mealPriceCode,
                    let dietaryCode = context.selection.dietaryCode,
                    let socialCode = context.selection.socialCode
                else { return nil }
                let normalizedNotes = context.notes.trimmingCharacters(in: .whitespacesAndNewlines)
                return ProfilePreferencesUpdateSubmission(
                    mealPriceCode: mealPriceCode,
                    dietaryCode: dietaryCode,
                    foodRestrictionCodes: context.selection.foodRestrictionCodes.sorted(),
                    foodRestrictionNotes: normalizedNotes.isEmpty ? nil : normalizedNotes,
                    languageCodes: context.selection.languageCodes.sorted(),
                    interestCodes: context.selection.interestCodes.sorted(),
                    socialCode: socialCode
                )
            }
            .flatMapLatest { [repository, saving, error] submission in
                repository.updatePreferences(submission)
                    .map(Optional.some)
                    .do(
                        onSubscribe: { saving.accept(true) },
                        onDispose: { saving.accept(false) }
                    )
                    .catch { requestError in
                        error.accept(requestError.localizedDescription)
                        return .just(nil)
                    }
            }
            .compactMap { $0 }
            .map { _ in DinnerPreferencesRoute.saved }
            .bind(to: route)
            .disposed(by: disposeBag)

        return Output(
            catalog: catalog.asDriver(),
            interests: interests.asDriver(),
            selectedMealPriceCode: selectedMealPriceCode.asDriver(),
            selectedDietaryCode: selectedDietaryCode.asDriver(),
            selectedFoodRestrictionCodes: selectedFoodRestrictionCodes.asDriver(),
            selectedLanguageCodes: selectedLanguageCodes.asDriver(),
            selectedInterestCodes: selectedInterestCodes.asDriver(),
            selectedSocialCode: selectedSocialCode.asDriver(),
            initialNotes: initialNotes.asSignal(),
            notesCountText: currentNotes
                .map { "\(min($0.count, 999))/300 · Se usa para planear el restaurante; no aparece en tu perfil público." }
                .asDriver(onErrorJustReturn: "0/300"),
            interestCountText: selectedInterestCodes
                .map { "\($0.count)/5" }
                .asDriver(onErrorJustReturn: "0/5"),
            canSave: canSave.asDriver(onErrorJustReturn: false),
            isLoading: loading.asDriver(),
            isSaving: saving.asDriver(),
            errorMessage: error.asSignal(),
            route: route.asSignal()
        )
    }

    private func bindToggle(
        _ source: Observable<String>,
        to relay: BehaviorRelay<Set<String>>
    ) {
        source
            .withLatestFrom(relay.asObservable()) { ($0, $1) }
            .map { code, current in
                var updated = current
                if updated.contains(code) {
                    updated.remove(code)
                } else {
                    updated.insert(code)
                }
                return updated
            }
            .bind(to: relay)
            .disposed(by: disposeBag)
    }

    private func bindLanguageToggle(_ source: Observable<String>) {
        source
            .withLatestFrom(selectedLanguageCodes.asObservable()) { ($0, $1) }
            .map { [error] code, current in
                var updated = current
                if updated.contains(code) {
                    guard updated.count > 1 else {
                        error.accept("Elige al menos un idioma para conversar.")
                        return updated
                    }
                    updated.remove(code)
                } else {
                    updated.insert(code)
                }
                return updated
            }
            .bind(to: selectedLanguageCodes)
            .disposed(by: disposeBag)
    }

    private func bindInterestToggle(_ source: Observable<String>) {
        source
            .withLatestFrom(selectedInterestCodes.asObservable()) { ($0, $1) }
            .map { [error] code, current in
                var updated = current
                if updated.contains(code) {
                    updated.remove(code)
                } else if updated.count < 5 {
                    updated.insert(code)
                } else {
                    error.accept("Elige hasta 5 intereses.")
                }
                return updated
            }
            .bind(to: selectedInterestCodes)
            .disposed(by: disposeBag)
    }
}
