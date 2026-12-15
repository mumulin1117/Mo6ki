import Foundation
import RxCocoa
import RxSwift

enum MyDinnersCategory: Int, CaseIterable {
    case upcoming
    case invitations
    case past

    var title: String {
        switch self {
        case .upcoming: return "Próximas"
        case .invitations: return "Invitaciones"
        case .past: return "Anteriores"
        }
    }
}

enum MyDinnersRoute {
    case createPlan
    case planDetails(id: UUID)
    case sentInvitationDetails(id: UUID)
}

struct MyDinnerCardContent {
    let id: UUID
    let title: String
    let badgeTitle: String
    let dateText: String
    let locationText: String
    let actionTitle: String
    let coverImageURL: URL?
    let isPast: Bool
}

struct MyDinnersContent {
    let pages: [[MyDinnerCardContent]]

    var counts: [Int] { pages.map(\.count) }
}

final class MyDinnersViewModel {
    struct Input {
        let load: Observable<Void>
        let categorySelected: Observable<Int>
        let createPlanTapped: Observable<Void>
        let planTapped: Observable<UUID>
    }

    struct Output {
        let content: Driver<MyDinnersContent>
        let selectedIndex: Driver<Int>
        let isLoading: Driver<Bool>
        let errorMessage: Signal<String>
        let route: Signal<MyDinnersRoute>
    }

    private let repository: DiscoverRepositoryType
    private let selectedIndex = BehaviorRelay(value: MyDinnersCategory.upcoming.rawValue)
    private let content = BehaviorRelay(
        value: MyDinnersContent(pages: MyDinnersCategory.allCases.map { _ in [] })
    )
    private let loading = BehaviorRelay(value: false)
    private let error = PublishRelay<String>()
    private let sentInvitationIDs = BehaviorRelay<Set<UUID>>(value: [])
    private let disposeBag = DisposeBag()

    init(repository: DiscoverRepositoryType) {
        self.repository = repository
    }

    func transform(input: Input) -> Output {
        input.categorySelected
            .filter { MyDinnersCategory(rawValue: $0) != nil }
            .distinctUntilChanged()
            .bind(to: selectedIndex)
            .disposed(by: disposeBag)

        input.load
            .withLatestFrom(loading.asObservable())
            .filter { !$0 }
            .flatMapLatest { [repository, loading, error] _ in
                repository.myPlans()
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
            .do(onNext: { [sentInvitationIDs] plans in
                sentInvitationIDs.accept(Set(plans.compactMap { plan in
                    plan.viewerIsHost && plan.joinPolicy == "invite_only" ? plan.id : nil
                }))
            })
            .map(Self.makeContent)
            .bind(to: content)
            .disposed(by: disposeBag)

        return Output(
            content: content.asDriver(),
            selectedIndex: selectedIndex.asDriver(),
            isLoading: loading.asDriver(),
            errorMessage: error.asSignal(),
            route: Observable.merge(
                input.createPlanTapped.map { MyDinnersRoute.createPlan },
                input.planTapped
                    .withLatestFrom(sentInvitationIDs) { ($0, $1) }
                    .map { id, invitationIDs in
                        invitationIDs.contains(id)
                            ? MyDinnersRoute.sentInvitationDetails(id: id)
                            : MyDinnersRoute.planDetails(id: id)
                    }
            )
            .asSignal(onErrorSignalWith: .empty())
        )
    }

    private static func makeContent(plans: [MyPlan]) -> MyDinnersContent {
        let grouped = Dictionary(grouping: plans) { plan in
            MyDinnersCategory(rawValue: categoryIndex(for: plan.category)) ?? .upcoming
        }
        let pages = MyDinnersCategory.allCases.map { category in
            (grouped[category] ?? []).map { plan in
                makeCardContent(from: plan, category: category)
            }
        }
        return MyDinnersContent(pages: pages)
    }

    private static func makeCardContent(
        from plan: MyPlan,
        category: MyDinnersCategory
    ) -> MyDinnerCardContent {
        let date = parseDate(plan.startsAt)
        let badgeTitle: String
        let actionTitle: String
        switch category {
        case .invitations:
            if plan.viewerIsHost && plan.joinPolicy == "invite_only" {
                badgeTitle = "Invitación enviada"
                actionTitle = "Ver invitación"
            } else if plan.viewerMembershipStatus == "rejected" {
                badgeTitle = "Rechazada"
                actionTitle = "Ver invitación"
            } else {
                badgeTitle = "✉  Respuesta pendiente"
                actionTitle = "Responder invitación"
            }
        case .past:
            badgeTitle = plan.status == "cancelled" ? "Cancelada" : "Completada"
            actionTitle = "Ver cena"
        case .upcoming:
            let isSentInvitation = plan.viewerIsHost && plan.joinPolicy == "invite_only"
            badgeTitle = isSentInvitation
                ? "Invitación enviada"
                : (plan.viewerIsHost
                   ? "Organizas"
                   : (plan.status == "confirmed" ? "Confirmada" : "Próximas"))
            actionTitle = isSentInvitation
                ? "Ver invitación"
                : (plan.viewerIsHost ? "Administrar cena" : "Ver detalles")
        }
        let location = [
            plan.areaName?.isEmpty == false ? plan.areaName : plan.venueName,
            plan.hostName.map { "Organizada por \($0)" }
        ]
        .compactMap { $0 }
        .joined(separator: " · ")
        return MyDinnerCardContent(
            id: plan.id,
            title: plan.title,
            badgeTitle: badgeTitle,
            dateText: date.map(dateFormatter.string) ?? "",
            locationText: location,
            actionTitle: actionTitle,
            coverImageURL: plan.coverImageUrl,
            isPast: category == .past
        )
    }

    private static func categoryIndex(for value: String) -> Int {
        switch value {
        case "invitations": return MyDinnersCategory.invitations.rawValue
        case "past": return MyDinnersCategory.past.rawValue
        default: return MyDinnersCategory.upcoming.rawValue
        }
    }

    private static func parseDate(_ value: String) -> Date? {
        fractionalISO8601Formatter.date(from: value)
            ?? iso8601Formatter.date(from: value)
    }

    private static let fractionalISO8601Formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let iso8601Formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_MX")
        formatter.dateFormat = "EEE, d MMM · HH:mm"
        return formatter
    }()
}
