import Foundation
import RxCocoa
import RxSwift

enum EditProfileRoute {
    case saved
}

private struct EditProfileSaveContext {
    let name: String
    let bio: String?
    let interestCodes: [String]
    let avatarData: Data?
    let canSave: Bool
}

final class EditProfileViewModel {
    struct Input {
        let load: Observable<Void>
        let name: Observable<String>
        let bio: Observable<String>
        let interestTapped: Observable<String>
        let avatarPickerTapped: Observable<Void>
        let avatarSelected: Observable<Data>
        let avatarSelectionFailed: Observable<String>
        let saveTapped: Observable<Void>
    }

    struct Output {
        let user: Driver<AuthenticatedUser?>
        let interests: Driver<[InterestOption]>
        let selectedCodes: Driver<Set<String>>
        let selectionCount: Driver<String>
        let avatarData: Driver<Data?>
        let canSave: Driver<Bool>
        let isLoading: Driver<Bool>
        let isSaving: Driver<Bool>
        let errorMessage: Signal<String>
        let showAvatarPicker: Signal<Void>
        let route: Signal<EditProfileRoute>
    }

    private let repository: AuthRepositoryType
    private let interestRepository: ProfileSetupRepositoryType
    private let permissionAuthorizer: MediaPermissionAuthorizing
    private let user = BehaviorRelay<AuthenticatedUser?>(value: nil)
    private let interests = BehaviorRelay<[InterestOption]>(value: [])
    private let selectedCodes = BehaviorRelay<Set<String>>(value: [])
    private let currentName = BehaviorRelay(value: "")
    private let currentBio = BehaviorRelay(value: "")
    private let selectedAvatarData = BehaviorRelay<Data?>(value: nil)
    private let loading = BehaviorRelay(value: false)
    private let saving = BehaviorRelay(value: false)
    private let error = PublishRelay<String>()
    private let route = PublishRelay<EditProfileRoute>()
    private let disposeBag = DisposeBag()

    init(
        repository: AuthRepositoryType,
        interestRepository: ProfileSetupRepositoryType,
        permissionAuthorizer: MediaPermissionAuthorizing
    ) {
        self.repository = repository
        self.interestRepository = interestRepository
        self.permissionAuthorizer = permissionAuthorizer
    }

    func transform(input: Input) -> Output {
        input.name.bind(to: currentName).disposed(by: disposeBag)
        input.bio.bind(to: currentBio).disposed(by: disposeBag)
        input.avatarSelected
            .map(Optional.some)
            .bind(to: selectedAvatarData)
            .disposed(by: disposeBag)
        input.avatarSelectionFailed.bind(to: error).disposed(by: disposeBag)

        let showAvatarPicker = PublishRelay<Void>()
        input.avatarPickerTapped
            .flatMapFirst { [permissionAuthorizer] in
                permissionAuthorizer.requestPhotoLibraryAccess().asObservable()
            }
            .subscribe(with: self) { owner, isGranted in
                if isGranted {
                    showAvatarPicker.accept(())
                } else {
                    owner.error.accept(
                        "Permite el acceso a tus fotos desde Configuración para elegir una imagen."
                    )
                }
            }
            .disposed(by: disposeBag)

        input.load
            .withLatestFrom(loading.asObservable())
            .filter { !$0 }
            .flatMapLatest { [repository, interestRepository, loading, error] _ in
                Single.zip(repository.currentUser(), interestRepository.interests())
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
                let loadedUser = result.0
                owner.user.accept(loadedUser)
                owner.interests.accept(result.1)
                owner.currentName.accept(loadedUser.name ?? "")
                owner.currentBio.accept(loadedUser.bio ?? "")
                owner.selectedCodes.accept(Set(loadedUser.interests.map(\.code)))
            })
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

        let normalizedName = currentName
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let normalizedBio = currentBio
            .map { value -> String? in
                let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines)
                return normalized.isEmpty ? nil : normalized
            }
        let canSave = Observable.combineLatest(
            normalizedName,
            normalizedBio,
            interests.asObservable(),
            loading.asObservable(),
            saving.asObservable()
        ) { name, bio, interests, loading, saving in
            (1...50).contains(name.count)
                && (bio?.count ?? 0) <= 500
                && !interests.isEmpty
                && !loading
                && !saving
        }
        .distinctUntilChanged()
        .share(replay: 1, scope: .whileConnected)

        let saveContext = Observable.combineLatest(
            normalizedName,
            normalizedBio,
            selectedCodes.asObservable(),
            selectedAvatarData.asObservable(),
            canSave
        ) { name, bio, selectedCodes, avatarData, canSave in
            EditProfileSaveContext(
                name: name,
                bio: bio,
                interestCodes: selectedCodes.sorted(),
                avatarData: avatarData,
                canSave: canSave
            )
        }
        input.saveTapped
            .withLatestFrom(saveContext)
            .filter(\.canSave)
            .flatMapLatest { [repository, saving, error] context in
                repository.updateProfile(
                    EditProfileSubmission(
                        name: context.name,
                        bio: context.bio,
                        interestCodes: context.interestCodes
                    )
                )
                .flatMap { updatedUser in
                    guard let avatarData = context.avatarData else {
                        return .just(updatedUser)
                    }
                    return repository.updateAvatar(avatarData)
                }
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
            .subscribe(with: self, onNext: { owner, updatedUser in
                owner.user.accept(updatedUser)
                owner.route.accept(.saved)
            })
            .disposed(by: disposeBag)

        return Output(
            user: user.asDriver(),
            interests: interests.asDriver(),
            selectedCodes: selectedCodes.asDriver(),
            selectionCount: selectedCodes
                .map { "\($0.count)/5" }
                .asDriver(onErrorJustReturn: "0/5"),
            avatarData: selectedAvatarData.asDriver(),
            canSave: canSave.asDriver(onErrorJustReturn: false),
            isLoading: loading.asDriver(),
            isSaving: saving.asDriver(),
            errorMessage: error.asSignal(),
            showAvatarPicker: showAvatarPicker.asSignal(),
            route: route.asSignal()
        )
    }
}
