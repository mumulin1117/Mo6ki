import Foundation
import RxCocoa
import RxSwift

enum PlanDetailDisplayState: String {
    case joinable
    case invitationPending = "invitation_pending"
    case invitationAccepted = "invitation_accepted"
    case invitationDeclined = "invitation_declined"
    case matching
    case confirmed
    case attendanceConfirmed = "attendance_confirmed"
    case checkedIn = "checked_in"
    case hostManaging = "host_managing"
    case completed
}

enum PlanDetailConfirmedAction {
    case join
    case cancel
}

enum PlanDetailConfirmationContent {
    case join(location: String, dateTime: String, price: String)
    case cancel(date: String)

    var action: PlanDetailConfirmedAction {
        switch self {
        case .join: return .join
        case .cancel: return .cancel
        }
    }
}

enum PlanDetailRoute {
    case icebreakers
    case reportConcern(UUID)
}

struct PlanDetailPersonContent: Equatable {
    let businessId: Int
    let name: String
    let avatarURL: URL?
    let subtitle: String
    let isViewer: Bool
    let isHost: Bool
}

struct PlanDetailContent: Equatable {
    let state: PlanDetailDisplayState
    let navigationTitle: String
    let statusText: String
    let eyebrow: String
    let heroTitle: String
    let heroSubtitle: String
    let cityText: String
    let areaText: String
    let locationText: String
    let capacityText: String
    let joinedText: String
    let seatsText: String
    let priceText: String
    let venueName: String?
    let venueAddress: String?
    let description: String?
    let coverImageURL: URL?
    let people: [PlanDetailPersonContent]
    let capacity: Int
    let primaryActionTitle: String?
    let primaryActionEnabled: Bool
    let secondaryActionTitle: String?
    let showsCancel: Bool
    let canFinish: Bool
    let isHost: Bool
    let planTitle: String
    let dateTimeText: String
    let restaurantStatusText: String?
    let canMarkRestaurantBooked: Bool
    let canCheckIn: Bool
    let allMembersAttendanceConfirmed: Bool
    let actionHint: String?
}

final class PlanDetailViewModel {
    struct Input {
        let load: Observable<Void>
        let primaryTapped: Observable<Void>
        let secondaryTapped: Observable<Void>
        let cancelTapped: Observable<Void>
        let helpTapped: Observable<Void>
        let feedbackTapped: Observable<Void>
        let reportTapped: Observable<Void>
        let confirmedAction: Observable<PlanDetailConfirmedAction>
    }

    struct Output {
        let content: Driver<PlanDetailContent?>
        let isLoading: Driver<Bool>
        let errorMessage: Signal<String>
        let toastMessage: Signal<String>
        let confirmation: Signal<PlanDetailConfirmationContent>
        let route: Signal<PlanDetailRoute>
    }

    private enum Action {
        case join
        case acceptInvitation
        case declineInvitation
        case confirmAttendance
        case checkIn
        case finish
        case cancel
        case markRestaurantBooked
    }

    private let planID: UUID
    private let repository: DiscoverRepositoryType
    private let detail = BehaviorRelay<PlanDetail?>(value: nil)
    private let loading = BehaviorRelay(value: false)
    private let error = PublishRelay<String>()
    private let toast = PublishRelay<String>()
    private let reload = PublishRelay<Void>()
    private let confirmation = PublishRelay<PlanDetailConfirmationContent>()
    private let route = PublishRelay<PlanDetailRoute>()
    private let disposeBag = DisposeBag()

    init(planID: UUID, repository: DiscoverRepositoryType) {
        self.planID = planID
        self.repository = repository
    }

    func transform(input: Input) -> Output {
        let clock = Observable<Int>
            .timer(.seconds(0), period: .seconds(30), scheduler: MainScheduler.instance)
            .map { _ in Date() }

        Observable.merge(input.load, reload.asObservable())
            .flatMapLatest { [repository, planID, loading, error] _ in
                repository.planDetails(id: planID)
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
            .bind(to: detail)
            .disposed(by: disposeBag)

        let primaryAction = input.primaryTapped
            .withLatestFrom(detail.compactMap { $0 })
            .compactMap { [confirmation, toast] detail -> Action? in
                let state = PlanDetailDisplayState(rawValue: detail.displayState) ?? .joinable
                switch state {
                case .joinable:
                    let content = Self.makeContent(from: detail, now: Date())
                    confirmation.accept(.join(
                        location: content.locationText,
                        dateTime: content.dateTimeText,
                        price: content.priceText
                    ))
                    return nil
                case .invitationPending, .invitationDeclined:
                    return .acceptInvitation
                case .invitationAccepted:
                    return nil
                case .confirmed:
                    return detail.canConfirmAttendance ? .confirmAttendance : nil
                case .attendanceConfirmed:
                    guard detail.allMembersAttendanceConfirmed else {
                        toast.accept("Esperando que todas las personas de la mesa confirmen su asistencia.")
                        return nil
                    }
                    guard Self.isCheckInWindowOpen(startsAt: detail.startsAt) else {
                        toast.accept("El registro se habilita 30 minutos antes de tu reservación.")
                        return nil
                    }
                    return .checkIn
                case .hostManaging:
                    if detail.canMarkRestaurantBooked { return .markRestaurantBooked }
                    if detail.canCheckIn { return .checkIn }
                    if detail.canFinish, detail.viewerCheckedInAt != nil { return .finish }
                    return nil
                case .matching, .checkedIn, .completed: return nil
                }
            }

        let finishAction = input.secondaryTapped
            .withLatestFrom(detail.compactMap { $0 })
            .compactMap { [toast] detail -> Action? in
                let state = PlanDetailDisplayState(rawValue: detail.displayState) ?? .joinable
                guard state == .checkedIn else {
                    if state == .matching {
                        toast.accept(
                            "Tu mesa se confirma cuando se ocupan todos los lugares. "
                            + "Los datos del restaurante se comparten después de formar la mesa."
                        )
                    }
                    return nil
                }
                guard detail.canFinish else {
                    toast.accept("Solo quien organiza puede finalizar esta cena.")
                    return nil
                }
                return .finish
            }

        let invitationDeclineAction = input.cancelTapped
            .withLatestFrom(detail.compactMap { $0 })
            .compactMap { detail -> Action? in
                let state = PlanDetailDisplayState(rawValue: detail.displayState) ?? .joinable
                switch state {
                case .invitationPending, .invitationAccepted:
                    return .declineInvitation
                default:
                    return nil
                }
            }

        input.cancelTapped
            .withLatestFrom(detail.compactMap { $0 })
            .filter { detail in
                let state = PlanDetailDisplayState(rawValue: detail.displayState) ?? .joinable
                return !Self.isInvitationState(state) && detail.canCancelMembership
            }
            .map { detail in
                let date = Self.parseDate(detail.startsAt).map(Self.dayFormatter.string) ?? ""
                return PlanDetailConfirmationContent.cancel(date: date)
            }
            .bind(to: confirmation)
            .disposed(by: disposeBag)

        let confirmedAction = input.confirmedAction.map { action -> Action in
            switch action {
            case .join: return .join
            case .cancel: return .cancel
            }
        }

        Observable.merge(
            primaryAction,
            finishAction,
            confirmedAction,
            invitationDeclineAction
        )
            .withLatestFrom(loading.asObservable()) { ($0, $1) }
            .filter { !$0.1 }
            .map(\.0)
            .flatMapLatest { [repository, planID, loading, error] action in
                let request: Completable
                switch action {
                case .join:
                    request = repository.joinPlan(id: planID)
                case .acceptInvitation:
                    request = repository.joinPlan(id: planID)
                case .declineInvitation:
                    request = repository.cancelMembership(id: planID)
                case .confirmAttendance:
                    request = repository.confirmAttendance(id: planID)
                case .checkIn:
                    request = repository.checkIn(id: planID)
                case .finish:
                    request = repository.finishPlan(id: planID)
                case .cancel:
                    request = repository.cancelMembership(id: planID)
                case .markRestaurantBooked:
                    request = repository.markRestaurantBooked(id: planID)
                }
                return request
                    .andThen(Single.just(action))
                    .do(
                        onSubscribe: { loading.accept(true) },
                        onDispose: { loading.accept(false) }
                    )
                    .catch { requestError in
                        error.accept(requestError.localizedDescription)
                        return .never()
                    }
            }
            .subscribe(with: self, onNext: { owner, _ in
                owner.reload.accept(())
            })
            .disposed(by: disposeBag)

        input.primaryTapped
            .withLatestFrom(detail.compactMap { $0 })
            .subscribe(with: self, onNext: { owner, detail in
                let state = PlanDetailDisplayState(rawValue: detail.displayState) ?? .joinable
                switch state {
                case .checkedIn:
                    owner.route.accept(.icebreakers)
                case .completed:
                    break
                case .hostManaging:
                    if !detail.canMarkRestaurantBooked && !detail.canCheckIn {
                        owner.toast.accept(
                            detail.canFinish && detail.viewerCheckedInAt != nil
                                ? "Solo quien organiza puede finalizar esta cena."
                                : "Esta cena está esperando el siguiente paso."
                        )
                    }
                case .joinable, .invitationPending, .invitationAccepted,
                     .invitationDeclined, .matching, .confirmed, .attendanceConfirmed:
                    break
                }
            })
            .disposed(by: disposeBag)

        input.reportTapped
            .map { [planID] in PlanDetailRoute.reportConcern(planID) }
            .bind(to: route)
            .disposed(by: disposeBag)

        return Output(
            content: Observable.combineLatest(detail.asObservable(), clock)
                .map { detail, now in
                    detail.map { Self.makeContent(from: $0, now: now) }
                }
                .asDriver(onErrorJustReturn: nil),
            isLoading: loading.asDriver(),
            errorMessage: error.asSignal(),
            toastMessage: toast.asSignal(),
            confirmation: confirmation.asSignal(),
            route: route.asSignal()
        )
    }

    private static func makeContent(
        from detail: PlanDetail,
        now: Date
    ) -> PlanDetailContent {
        let state = PlanDetailDisplayState(rawValue: detail.displayState) ?? .joinable
        let startsAt = parseDate(detail.startsAt)
        let dayText = startsAt.map(dayFormatter.string) ?? ""
        let timeText = startsAt.map(timeFormatter.string) ?? ""
        let dateTimeText = [dayText, timeText].filter { !$0.isEmpty }.joined(separator: " · ")
        let locationText = [detail.areaName, detail.city]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
        let heroTitle = [dayText, timeText].filter { !$0.isEmpty }.joined(separator: "\n")
        let statusText: String
        switch state {
        case .joinable:
            let seatSuffix = detail.remainingCapacity == 1 ? "lugar" : "lugares"
            statusText = "Mesa para \(detail.capacity) · \(detail.remainingCapacity) \(seatSuffix) disponibles"
        case .invitationPending:
            statusText = "Respuesta pendiente"
        case .invitationAccepted:
            statusText = "Estás dentro"
        case .invitationDeclined:
            statusText = "Rechazada"
        case .matching:
            statusText = "Selección en curso"
        case .confirmed:
            statusText = "Tu mesa está lista"
        case .attendanceConfirmed:
            statusText = "Tu asistencia está confirmada"
        case .checkedIn:
            statusText = "Registrado"
        case .hostManaging:
            switch detail.status {
            case "confirmed": statusText = "Confirmada"
            case "in_progress": statusText = "En curso"
            default: statusText = "Invitando amistades"
            }
        case .completed:
            statusText = "Completada"
        }
        let people = detail.users.map { user in
            PlanDetailPersonContent(
                businessId: user.businessId,
                name: user.isViewer ? "Tú" : (user.name ?? "Invitado"),
                avatarURL: user.avatarUrl,
                subtitle: user.isViewer
                    ? "Tu lugar en la mesa"
                    : (state == .completed ? "En tu mesa" : "Compañero de mesa"),
                isViewer: user.isViewer,
                isHost: user.isHost
            )
        }
        let primaryActionTitle: String?
        switch state {
        case .joinable: primaryActionTitle = "Unirme a la cena"
        case .invitationPending, .invitationDeclined:
            primaryActionTitle = "Aceptar invitación"
        case .invitationAccepted:
            primaryActionTitle = nil
        case .matching: primaryActionTitle = nil
        case .confirmed: primaryActionTitle = "Confirmar asistencia"
        case .attendanceConfirmed: primaryActionTitle = "Estoy en el restaurante"
        case .checkedIn: primaryActionTitle = "Abrir preguntas para romper el hielo"
        case .hostManaging:
            if detail.canMarkRestaurantBooked {
                primaryActionTitle = "Marcar restaurante como reservado"
            } else if detail.canCheckIn {
                primaryActionTitle = "Estoy en el restaurante"
            } else if detail.canFinish, detail.viewerCheckedInAt != nil {
                primaryActionTitle = "Finalizar cena"
            } else {
                primaryActionTitle = nil
            }
        case .completed: primaryActionTitle = nil
        }
        let secondaryActionTitle: String?
        switch state {
        case .matching: secondaryActionTitle = "Cómo funciona la selección"
        case .checkedIn: secondaryActionTitle = "Finalizar cena"
        case .joinable, .invitationPending, .invitationAccepted,
             .invitationDeclined, .confirmed, .attendanceConfirmed,
             .hostManaging, .completed:
            secondaryActionTitle = nil
        }
        let checkInWindowOpen = isCheckInWindowOpen(startsAt: detail.startsAt, now: now)
        let primaryActionEnabled: Bool
        switch state {
        case .attendanceConfirmed:
            primaryActionEnabled = detail.allMembersAttendanceConfirmed && checkInWindowOpen
        case .confirmed:
            primaryActionEnabled = detail.canConfirmAttendance
        default:
            primaryActionEnabled = primaryActionTitle != nil
        }
        let actionHint: String?
        if state == .attendanceConfirmed, !detail.allMembersAttendanceConfirmed {
            actionHint = "Esperando que todos confirmen su asistencia."
        } else if state == .attendanceConfirmed, !checkInWindowOpen {
            actionHint = "El registro se habilita 30 minutos antes de tu reservación."
        } else {
            actionHint = nil
        }
        return PlanDetailContent(
            state: state,
            navigationTitle: isInvitationState(state)
                ? "Cena con amistades"
                : (state == .joinable
                    ? "Detalles de la cena"
                    : (state == .hostManaging ? "Cena con amistades" : "Tu cena")),
            statusText: statusText,
            eyebrow: state == .joinable ? "CONOCE GENTE NUEVA" : "BUENA COMIDA, NUEVAS AMISTADES",
            heroTitle: heroTitle,
            heroSubtitle: locationText,
            cityText: detail.city,
            areaText: detail.areaName ?? detail.city,
            locationText: locationText,
            capacityText: "Mesa para \(detail.capacity)",
            joinedText: "\(detail.activeUserCount)/\(detail.capacity) se unieron",
            seatsText: "\(detail.remainingCapacity) lugares disponibles",
            priceText: priceText(
                minimum: detail.priceMin,
                maximum: detail.priceMax,
                currencyCode: detail.currencyCode
            ),
            venueName: detail.venueName,
            venueAddress: detail.address,
            description: detail.description,
            coverImageURL: detail.coverImageUrl,
            people: people,
            capacity: detail.capacity,
            primaryActionTitle: primaryActionTitle,
            primaryActionEnabled: primaryActionEnabled,
            secondaryActionTitle: secondaryActionTitle,
            showsCancel: isInvitationState(state) || detail.canCancelMembership,
            canFinish: detail.canFinish,
            isHost: detail.viewerIsHost,
            planTitle: detail.title,
            dateTimeText: dateTimeText,
            restaurantStatusText: state == .hostManaging
                ? (detail.restaurantBookedAt == nil
                    ? "Reservación pendiente"
                    : "Restaurante reservado")
                : nil,
            canMarkRestaurantBooked: detail.canMarkRestaurantBooked,
            canCheckIn: detail.canCheckIn,
            allMembersAttendanceConfirmed: detail.allMembersAttendanceConfirmed,
            actionHint: actionHint
        )
    }

    private static func isInvitationState(_ state: PlanDetailDisplayState) -> Bool {
        switch state {
        case .invitationPending, .invitationAccepted, .invitationDeclined:
            return true
        default:
            return false
        }
    }

    private static func isCheckInWindowOpen(startsAt: String, now: Date = Date()) -> Bool {
        guard let startDate = parseDate(startsAt) else { return false }
        return now >= startDate.addingTimeInterval(-30 * 60)
    }

    private static func parseDate(_ value: String) -> Date? {
        fractionalISO8601Formatter.date(from: value) ?? iso8601Formatter.date(from: value)
    }

    private static func priceText(
        minimum: String?,
        maximum: String?,
        currencyCode: String?
    ) -> String {
        guard let minimum, let maximum, let currencyCode else { return "" }
        let symbol: String
        switch currencyCode {
        case "USD": symbol = "$"
        case "EUR": symbol = "€"
        case "GBP": symbol = "£"
        case "CNY": symbol = "¥"
        default: symbol = "\(currencyCode) "
        }
        return "\(symbol)\(compactPrice(minimum))–\(compactPrice(maximum)) / persona"
    }

    private static func compactPrice(_ value: String) -> String {
        value.hasSuffix(".00") ? String(value.dropLast(3)) : value
    }

    private static let iso8601Formatter = ISO8601DateFormatter()
    private static let fractionalISO8601Formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_MX")
        formatter.dateFormat = "EEE, d MMM"
        return formatter
    }()
    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_MX")
        formatter.setLocalizedDateFormatFromTemplate("jm")
        return formatter
    }()
}
