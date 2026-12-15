import Foundation
import RxCocoa
import RxSwift

enum CreatePlanPhotoState: Equatable {
    case empty
    case preparing
    case ready
    case tooLarge
}

enum CreatePlanPhotoEvent {
    case preparing
    case selected(byteCount: Int)
    case removed
}

struct CreatePlanInviteeContent: Equatable {
    let invitee: PlanInvitee
    let isSelected: Bool
}

struct CreatePlanFormContent: Equatable {
    let accessMode: CreatePlanAccessMode?
    let capacity: Int?
    let invitees: [CreatePlanInviteeContent]
    let locations: [DiscoverLocation]
    let startsAt: Date
    let selectedCityCode: String?
    let customCityName: String
    let priceMinimum: Int
    let priceMaximum: Int
    let isSubmitting: Bool
    let canSubmit: Bool
    let photoState: CreatePlanPhotoState
}

enum CreatePlanRoute {
    case created(UUID, CreatePlanAccessMode)
}

final class CreatePlanViewModel {
    struct Input {
        let viewWillAppear: Observable<Void>
        let titleChanged: Observable<String>
        let accessModeTapped: Observable<CreatePlanAccessMode>
        let capacityTapped: Observable<Int>
        let inviteeTapped: Observable<Int>
        let dateChanged: Observable<Date>
        let timeChanged: Observable<Date>
        let cityNameChanged: Observable<String>
        let cityTapped: Observable<String>
        let priceRangeChanged: Observable<(Int, Int)>
        let photoPickerTapped: Observable<Void>
        let photoEvent: Observable<CreatePlanPhotoEvent>
        let submitTapped: Observable<Void>
    }

    struct Output {
        let form: Driver<CreatePlanFormContent>
        let errorMessage: Signal<String>
        let showPhotoPicker: Signal<Void>
        let route: Signal<CreatePlanRoute>
    }

    private static let maximumPhotoByteCount = 5 * 1_024 * 1_024

    private let repository: DiscoverRepositoryType
    private let permissionAuthorizer: MediaPermissionAuthorizing
    private let scheduler: any SchedulerType
    private let title = BehaviorRelay(value: "")
    private let accessMode = BehaviorRelay<CreatePlanAccessMode?>(value: nil)
    private let capacity = BehaviorRelay<Int?>(value: nil)
    private let invitees = BehaviorRelay<[PlanInvitee]>(value: [])
    private let locations = BehaviorRelay<[DiscoverLocation]>(value: [])
    private let selectedInviteeIDs = BehaviorRelay<Set<Int>>(value: [])
    private let selectedDate = BehaviorRelay<Date>(value: CreatePlanViewModel.defaultStartDate())
    private let cityCode = BehaviorRelay<String?>(value: nil)
    private let customCityName = BehaviorRelay(value: "")
    private let priceMinimum = BehaviorRelay(value: 25)
    private let priceMaximum = BehaviorRelay(value: 40)
    private let photoState = BehaviorRelay<CreatePlanPhotoState>(value: .empty)
    private let isSubmitting = BehaviorRelay(value: false)
    private let errorRelay = PublishRelay<String>()
    private let routeRelay = PublishRelay<CreatePlanRoute>()
    private let disposeBag = DisposeBag()

    init(
        repository: DiscoverRepositoryType,
        permissionAuthorizer: MediaPermissionAuthorizing,
        scheduler: any SchedulerType = MainScheduler.instance
    ) {
        self.repository = repository
        self.permissionAuthorizer = permissionAuthorizer
        self.scheduler = scheduler
    }

    func transform(input: Input) -> Output {
        input.titleChanged
            .bind(to: title)
            .disposed(by: disposeBag)
        input.accessModeTapped
            .subscribe(with: self) { owner, mode in
                owner.accessMode.accept(mode)
                if mode == .public {
                    owner.selectedInviteeIDs.accept([])
                }
            }
            .disposed(by: disposeBag)
        input.capacityTapped
            .bind(to: capacity)
            .disposed(by: disposeBag)
        input.inviteeTapped
            .subscribe(with: self) { owner, businessID in
                var selection = owner.selectedInviteeIDs.value
                if selection.contains(businessID) {
                    selection.remove(businessID)
                } else {
                    selection.insert(businessID)
                }
                owner.selectedInviteeIDs.accept(selection)
            }
            .disposed(by: disposeBag)
        input.dateChanged
            .subscribe(with: self) { owner, date in
                owner.replaceDate(with: date)
            }
            .disposed(by: disposeBag)
        input.timeChanged
            .subscribe(with: self) { owner, date in
                owner.replaceTime(with: date)
            }
            .disposed(by: disposeBag)
        input.cityNameChanged
            .subscribe(with: self) { owner, cityName in
                owner.customCityName.accept(cityName)
                if !cityName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    owner.cityCode.accept(nil)
                }
            }
            .disposed(by: disposeBag)
        input.cityTapped
            .subscribe(with: self) { owner, cityCode in
                owner.cityCode.accept(cityCode)
                owner.customCityName.accept("")
            }
            .disposed(by: disposeBag)
        input.priceRangeChanged
            .subscribe(with: self) { owner, range in
                owner.priceMinimum.accept(range.0)
                owner.priceMaximum.accept(range.1)
            }
            .disposed(by: disposeBag)
        input.photoEvent
            .subscribe(with: self) { owner, event in
                switch event {
                case .preparing:
                    owner.photoState.accept(.preparing)
                case let .selected(byteCount):
                    owner.photoState.accept(
                        byteCount <= Self.maximumPhotoByteCount ? .ready : .tooLarge
                    )
                case .removed:
                    owner.photoState.accept(.empty)
                }
            }
            .disposed(by: disposeBag)

        let showPhotoPicker = PublishRelay<Void>()
        input.photoPickerTapped
            .flatMapFirst { [permissionAuthorizer] in
                permissionAuthorizer.requestPhotoLibraryAccess().asObservable()
            }
            .subscribe(with: self) { owner, isGranted in
                if isGranted {
                    showPhotoPicker.accept(())
                } else {
                    owner.errorRelay.accept(
                        "Permite el acceso a tus fotos desde Configuración para elegir una imagen."
                    )
                }
            }
            .disposed(by: disposeBag)

        input.viewWillAppear
            .take(1)
            .flatMapLatest { [repository] in
                Single.zip(repository.planInvitees(), repository.locations())
                    .asObservable()
                    .materialize()
            }
            .observe(on: scheduler)
            .subscribe(with: self) { owner, event in
                switch event {
                case let .next((invitees, locations)):
                    owner.invitees.accept(invitees)
                    owner.locations.accept(locations)
                    if owner.cityCode.value == nil {
                        owner.cityCode.accept(locations.first?.cityCode)
                    }
                case let .error(error):
                    owner.errorRelay.accept(error.localizedDescription)
                case .completed:
                    break
                }
            }
            .disposed(by: disposeBag)

        input.submitTapped
            .withLatestFrom(makeSubmission())
            .filter { $0 != nil }
            .compactMap { $0 }
            .do(onNext: { [weak self] _ in
                guard let self = self else { return }
                self.isSubmitting.accept(true)
            })
            .flatMapLatest { [repository] submission in
                repository.createPlan(submission).asObservable().materialize()
            }
            .observe(on: scheduler)
            .subscribe(with: self) { owner, event in
                owner.isSubmitting.accept(false)
                switch event {
                case let .next(plan):
                    guard let mode = owner.accessMode.value else { return }
                    owner.routeRelay.accept(.created(plan.id, mode))
                case let .error(error):
                    owner.errorRelay.accept(error.localizedDescription)
                case .completed:
                    break
                }
            }
            .disposed(by: disposeBag)

        let coreSelection = Observable.combineLatest(
            accessMode,
            capacity,
            invitees,
            selectedInviteeIDs
        )
        let form = Observable.combineLatest(
            coreSelection,
            locations,
            selectedDate,
            Observable.combineLatest(cityCode, customCityName),
            Observable.combineLatest(priceMinimum, priceMaximum),
            isSubmitting,
            photoState
        ) { coreSelection, locations, startsAt, citySelection, prices, isSubmitting, photoState in
            let (accessMode, capacity, invitees, selectedIDs) = coreSelection
            let cityCode = citySelection.0
            let customCityName = citySelection.1
            let normalizedCityName = customCityName.trimmingCharacters(in: .whitespacesAndNewlines)
            return CreatePlanFormContent(
                accessMode: accessMode,
                capacity: capacity,
                invitees: invitees.map {
                    CreatePlanInviteeContent(
                        invitee: $0,
                        isSelected: selectedIDs.contains($0.businessId)
                    )
                },
                locations: locations,
                startsAt: startsAt,
                selectedCityCode: cityCode,
                customCityName: customCityName,
                priceMinimum: prices.0,
                priceMaximum: prices.1,
                isSubmitting: isSubmitting,
                canSubmit: accessMode != nil
                    && capacity != nil
                    && (capacity ?? 0) >= selectedIDs.count + 1
                    && (accessMode == .public || !selectedIDs.isEmpty)
                    && (cityCode != nil || !normalizedCityName.isEmpty)
                    && photoState == .ready
                    && !isSubmitting,
                photoState: photoState
            )
        }

        return Output(
            form: form.asDriver(onErrorDriveWith: .empty()),
            errorMessage: errorRelay.asSignal(),
            showPhotoPicker: showPhotoPicker.asSignal(),
            route: routeRelay.asSignal()
        )
    }

    private func makeSubmission() -> Observable<CreatePlanSubmission?> {
        let dinner = Observable.combineLatest(
            title,
            accessMode,
            capacity,
            selectedInviteeIDs,
            selectedDate
        )
        let details = Observable.combineLatest(
            cityCode,
            customCityName,
            priceMinimum,
            priceMaximum,
            photoState
        )
        return Observable.combineLatest(
            dinner,
            details
        ) { dinner, details in
            let (title, accessMode, capacity, inviteeIDs, startsAt) = dinner
            let (cityCode, customCityName, priceMinimum, priceMaximum, photoState) = details
            let normalizedCityName = customCityName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let accessMode,
                  let capacity,
                  capacity >= inviteeIDs.count + 1,
                  accessMode == .public || !inviteeIDs.isEmpty,
                  cityCode != nil || !normalizedCityName.isEmpty,
                  photoState == .ready else { return nil }
            let normalizedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
            return CreatePlanSubmission(
                title: normalizedTitle.isEmpty ? nil : normalizedTitle,
                accessMode: accessMode,
                capacity: capacity,
                invitedBusinessIDs: accessMode == .invitation ? inviteeIDs.sorted() : [],
                startsAt: startsAt,
                cityCode: cityCode,
                cityName: normalizedCityName.isEmpty ? nil : normalizedCityName,
                areaName: nil,
                venueName: nil,
                priceMinimum: priceMinimum,
                priceMaximum: priceMaximum,
                currencyCode: "USD"
            )
        }
    }

    private func replaceDate(with date: Date) {
        let calendar = Calendar.current
        let time = calendar.dateComponents([.hour, .minute], from: selectedDate.value)
        var components = calendar.dateComponents([.year, .month, .day], from: date)
        components.hour = time.hour
        components.minute = time.minute
        if let combined = calendar.date(from: components) {
            selectedDate.accept(combined)
        }
    }

    private func replaceTime(with date: Date) {
        let calendar = Calendar.current
        let day = calendar.dateComponents([.year, .month, .day], from: selectedDate.value)
        var components = calendar.dateComponents([.hour, .minute], from: date)
        components.year = day.year
        components.month = day.month
        components.day = day.day
        if let combined = calendar.date(from: components) {
            selectedDate.accept(combined)
        }
    }

    private static func defaultStartDate() -> Date {
        let calendar = Calendar.current
        let now = Date()
        var components = DateComponents()
        components.weekday = 6
        components.hour = 19
        components.minute = 0
        return calendar.nextDate(
            after: now,
            matching: components,
            matchingPolicy: .nextTime
        ) ?? now.addingTimeInterval(86_400)
    }
}
