import Foundation
import RxCocoa
import RxSwift

enum ProfilePreferencesRoute {
    case authenticated
}

enum ProfilePreferencesValidationTarget {
    case mealPrice
    case dietary
    case foodRestrictions
    case notes
    case languages
    case social
}

private struct ProfilePreferenceSelection {
    let mealPriceCode: String?
    let dietaryCode: String?
    let foodRestrictionCodes: Set<String>
    let languageCodes: Set<String>
    let socialCode: String?
}

private struct ProfilePreferencesValidationContext {
    let selection: ProfilePreferenceSelection
    let notes: String
    let hasCatalog: Bool
    let isBusy: Bool
}

final class ProfilePreferencesViewModel {
    struct Input {
        let load: Observable<Void>
        let mealPriceTapped: Observable<String>
        let dietaryTapped: Observable<String>
        let foodRestrictionTapped: Observable<String>
        let languageTapped: Observable<String>
        let socialTapped: Observable<String>
        let notes: Observable<String>
        let saveTapped: Observable<Void>
    }

    struct Output {
        let mealPriceOptions: Driver<[ProfilePreferenceOption]>
        let dietaryOptions: Driver<[ProfilePreferenceOption]>
        let foodRestrictionOptions: Driver<[ProfilePreferenceOption]>
        let languageOptions: Driver<[ProfilePreferenceOption]>
        let socialOptions: Driver<[ProfilePreferenceOption]>
        let selectedMealPriceCode: Driver<String?>
        let selectedDietaryCode: Driver<String?>
        let selectedFoodRestrictionCodes: Driver<Set<String>>
        let selectedLanguageCodes: Driver<Set<String>>
        let selectedSocialCode: Driver<String?>
        let notesCountText: Driver<String>
        let canSave: Driver<Bool>
        let isLoading: Driver<Bool>
        let mealPriceError: Driver<String?>
        let dietaryError: Driver<String?>
        let foodRestrictionsError: Driver<String?>
        let notesError: Driver<String?>
        let languagesError: Driver<String?>
        let socialError: Driver<String?>
        let validationTarget: Signal<ProfilePreferencesValidationTarget>
        let errorMessage: Signal<String>
        let route: Signal<ProfilePreferencesRoute>
    }

    private let draft: ProfileBasicsDraft
    private let repository: ProfileSetupRepositoryType
    private let catalog = BehaviorRelay<ProfilePreferenceCatalog?>(value: nil)
    private let selectedMealPriceCode = BehaviorRelay<String?>(value: nil)
    private let selectedDietaryCode = BehaviorRelay<String?>(value: nil)
    private let selectedFoodRestrictionCodes = BehaviorRelay<Set<String>>(value: [])
    private let selectedLanguageCodes = BehaviorRelay<Set<String>>(value: [])
    private let selectedSocialCode = BehaviorRelay<String?>(value: nil)
    private let loading = BehaviorRelay(value: false)
    private let saving = BehaviorRelay(value: false)
    private let mealPriceError = BehaviorRelay<String?>(value: nil)
    private let dietaryError = BehaviorRelay<String?>(value: nil)
    private let foodRestrictionsError = BehaviorRelay<String?>(value: nil)
    private let notesError = BehaviorRelay<String?>(value: nil)
    private let languagesError = BehaviorRelay<String?>(value: nil)
    private let socialError = BehaviorRelay<String?>(value: nil)
    private let validationTarget = PublishRelay<ProfilePreferencesValidationTarget>()
    private let submission = PublishRelay<ProfileSetupSubmission>()
    private let error = PublishRelay<String>()
    private let route = PublishRelay<ProfilePreferencesRoute>()
    private let disposeBag = DisposeBag()

    init(draft: ProfileBasicsDraft, repository: ProfileSetupRepositoryType) {
        self.draft = draft
        self.repository = repository
    }

    func transform(input: Input) -> Output {
        let notes = input.notes
            .distinctUntilChanged()
            .share(replay: 1, scope: .whileConnected)
        notes
            .filter { $0.count <= 300 }
            .map { _ in nil }
            .bind(to: notesError)
            .disposed(by: disposeBag)

        input.load
            .withLatestFrom(loading.asObservable())
            .filter { !$0 }
            .flatMapLatest { [repository, loading, error] _ in
                repository.preferenceCatalog()
                    .do(
                        onSubscribe: { loading.accept(true) },
                        onDispose: { loading.accept(false) }
                    )
                    .catch { requestError in
                        error.accept(requestError.localizedDescription)
                        return .never()
                    }
            }
            .subscribe(with: self, onNext: { owner, catalog in
                owner.catalog.accept(catalog)
            })
            .disposed(by: disposeBag)

        input.mealPriceTapped
            .subscribe(with: self, onNext: { owner, code in
                owner.selectedMealPriceCode.accept(code)
                owner.mealPriceError.accept(nil)
            })
            .disposed(by: disposeBag)
        input.dietaryTapped
            .subscribe(with: self, onNext: { owner, code in
                owner.selectedDietaryCode.accept(code)
                owner.dietaryError.accept(nil)
            })
            .disposed(by: disposeBag)
        input.socialTapped
            .subscribe(with: self, onNext: { owner, code in
                owner.selectedSocialCode.accept(code)
                owner.socialError.accept(nil)
            })
            .disposed(by: disposeBag)
        bindToggle(input.foodRestrictionTapped, to: selectedFoodRestrictionCodes)
        selectedFoodRestrictionCodes
            .filter { !$0.isEmpty }
            .map { _ in nil }
            .bind(to: foodRestrictionsError)
            .disposed(by: disposeBag)
        bindLanguageToggle(input.languageTapped)

        let selection = Observable.combineLatest(
            selectedMealPriceCode.asObservable(),
            selectedDietaryCode.asObservable(),
            selectedFoodRestrictionCodes.asObservable(),
            selectedLanguageCodes.asObservable(),
            selectedSocialCode.asObservable()
        ) { mealPrice, dietary, restrictions, languages, social in
            ProfilePreferenceSelection(
                mealPriceCode: mealPrice,
                dietaryCode: dietary,
                foodRestrictionCodes: restrictions,
                languageCodes: languages,
                socialCode: social
            )
        }
        .share(replay: 1, scope: .whileConnected)
        let isBusy = Observable.combineLatest(
            loading.asObservable(),
            saving.asObservable()
        ) { $0 || $1 }
        let canSave = Observable.combineLatest(
            catalog.map { $0 != nil },
            selection,
            notes.map(\.count),
            isBusy
        ) { hasCatalog, selection, notesCount, isBusy in
            hasCatalog
                && selection.mealPriceCode != nil
                && selection.dietaryCode != nil
                && !selection.foodRestrictionCodes.isEmpty
                && !selection.languageCodes.isEmpty
                && selection.socialCode != nil
                && notesCount <= 300
                && !isBusy
        }
        .distinctUntilChanged()
        .share(replay: 1, scope: .whileConnected)

        let validationContext = Observable.combineLatest(
            selection,
            notes,
            catalog.map { $0 != nil },
            isBusy
        ) { selection, notes, hasCatalog, isBusy in
            ProfilePreferencesValidationContext(
                selection: selection,
                notes: notes,
                hasCatalog: hasCatalog,
                isBusy: isBusy
            )
        }
        input.saveTapped
            .withLatestFrom(validationContext)
            .subscribe(with: self, onNext: { owner, context in
                owner.validateAndSave(context)
            })
            .disposed(by: disposeBag)

        submission
            .flatMapLatest { [repository, saving, error] submission in
                repository.completeProfile(submission)
                    .do(
                        onSubscribe: { saving.accept(true) },
                        onDispose: { saving.accept(false) }
                    )
                    .catch { requestError in
                        error.accept(requestError.localizedDescription)
                        return .never()
                    }
            }
            .map { _ in ProfilePreferencesRoute.authenticated }
            .bind(to: route)
            .disposed(by: disposeBag)

        let emptyOptions: [ProfilePreferenceOption] = []
        return Output(
            mealPriceOptions: catalog.map { $0?.mealPricePreferences ?? emptyOptions }.asDriver(onErrorJustReturn: []),
            dietaryOptions: catalog.map { $0?.dietaryPreferences ?? emptyOptions }.asDriver(onErrorJustReturn: []),
            foodRestrictionOptions: catalog.map { $0?.foodRestrictions ?? emptyOptions }.asDriver(onErrorJustReturn: []),
            languageOptions: catalog.map { $0?.languages ?? emptyOptions }.asDriver(onErrorJustReturn: []),
            socialOptions: catalog.map { $0?.socialPreferences ?? emptyOptions }.asDriver(onErrorJustReturn: []),
            selectedMealPriceCode: selectedMealPriceCode.asDriver(),
            selectedDietaryCode: selectedDietaryCode.asDriver(),
            selectedFoodRestrictionCodes: selectedFoodRestrictionCodes.asDriver(),
            selectedLanguageCodes: selectedLanguageCodes.asDriver(),
            selectedSocialCode: selectedSocialCode.asDriver(),
            notesCountText: notes
                .map {
                    "\(min($0.count, 999))/300 · Se usa para planear el restaurante; no aparece en tu perfil público."
                }
                .asDriver(
                    onErrorJustReturn: "0/300 · Se usa para planear el restaurante; no aparece en tu perfil público."
                ),
            canSave: canSave.asDriver(onErrorJustReturn: false),
            isLoading: isBusy.asDriver(onErrorJustReturn: false),
            mealPriceError: mealPriceError.asDriver(),
            dietaryError: dietaryError.asDriver(),
            foodRestrictionsError: foodRestrictionsError.asDriver(),
            notesError: notesError.asDriver(),
            languagesError: languagesError.asDriver(),
            socialError: socialError.asDriver(),
            validationTarget: validationTarget.asSignal(),
            errorMessage: error.asSignal(),
            route: route.asSignal()
        )
    }

    private func validateAndSave(_ context: ProfilePreferencesValidationContext) {
        let currentMealPriceError = context.selection.mealPriceCode == nil
            ? "Selecciona un presupuesto de comida."
            : nil
        let currentDietaryError = context.selection.dietaryCode == nil
            ? "Selecciona un estilo de alimentación."
            : nil
        let currentFoodRestrictionsError = context.selection.foodRestrictionCodes.isEmpty
            ? "Selecciona al menos un alimento que evitas."
            : nil
        let currentNotesError = context.notes.count > 300
            ? "Usa 300 caracteres o menos."
            : nil
        let currentLanguagesError = context.selection.languageCodes.isEmpty
            ? "Selecciona al menos un idioma para guardar."
            : nil
        let currentSocialError = context.selection.socialCode == nil
            ? "Selecciona tu energía social."
            : nil

        mealPriceError.accept(currentMealPriceError)
        dietaryError.accept(currentDietaryError)
        foodRestrictionsError.accept(currentFoodRestrictionsError)
        notesError.accept(currentNotesError)
        languagesError.accept(currentLanguagesError)
        socialError.accept(currentSocialError)

        if currentMealPriceError != nil {
            validationTarget.accept(.mealPrice)
            return
        }
        if currentDietaryError != nil {
            validationTarget.accept(.dietary)
            return
        }
        if currentFoodRestrictionsError != nil {
            validationTarget.accept(.foodRestrictions)
            return
        }
        if currentNotesError != nil {
            validationTarget.accept(.notes)
            return
        }
        if currentLanguagesError != nil {
            validationTarget.accept(.languages)
            return
        }
        if currentSocialError != nil {
            validationTarget.accept(.social)
            return
        }
        guard context.hasCatalog, !context.isBusy else { return }
        guard
            let mealPrice = context.selection.mealPriceCode,
            let dietary = context.selection.dietaryCode,
            let social = context.selection.socialCode
        else { return }

        let normalizedNotes = context.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        submission.accept(
            ProfileSetupSubmission(
                basics: draft,
                mealPriceCode: mealPrice,
                dietaryCode: dietary,
                foodRestrictionCodes: context.selection.foodRestrictionCodes.sorted(),
                foodRestrictionNotes: normalizedNotes.isEmpty ? nil : normalizedNotes,
                languageCodes: context.selection.languageCodes.sorted(),
                socialCode: social
            )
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
            .subscribe(with: self, onNext: { owner, updated in
                owner.selectedLanguageCodes.accept(updated)
                if !updated.isEmpty {
                    owner.languagesError.accept(nil)
                }
            })
            .disposed(by: disposeBag)
    }
}
