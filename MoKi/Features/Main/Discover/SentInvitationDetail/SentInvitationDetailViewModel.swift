import Foundation
import RxCocoa
import RxSwift

struct SentInvitationPersonContent: Equatable {
    let name: String
    let status: String
}

struct SentInvitationDetailContent: Equatable {
    let title: String
    let summary: String
    let people: [SentInvitationPersonContent]
}

final class SentInvitationDetailViewModel {
    struct Input {
        let viewWillAppear: Observable<Void>
    }

    struct Output {
        let content: Driver<SentInvitationDetailContent?>
        let isLoading: Driver<Bool>
        let errorMessage: Signal<String>
    }

    private let planID: UUID
    private let repository: DiscoverRepositoryType
    private let contentRelay = BehaviorRelay<SentInvitationDetailContent?>(value: nil)
    private let loadingRelay = BehaviorRelay(value: false)
    private let errorRelay = PublishRelay<String>()
    private let disposeBag = DisposeBag()

    init(planID: UUID, repository: DiscoverRepositoryType) {
        self.planID = planID
        self.repository = repository
    }

    func transform(input: Input) -> Output {
        input.viewWillAppear
            .do(onNext: { [weak self] in
                guard let self = self else { return }
                self.loadingRelay.accept(true)
            })
            .flatMapLatest { [repository, planID] in
                repository.sentInvitationDetails(id: planID)
                    .asObservable()
                    .materialize()
            }
            .subscribe(with: self) { owner, event in
                owner.loadingRelay.accept(false)
                switch event {
                case let .next(detail):
                    owner.contentRelay.accept(Self.makeContent(detail))
                case let .error(error):
                    owner.errorRelay.accept(error.localizedDescription)
                case .completed:
                    break
                }
            }
            .disposed(by: disposeBag)

        return Output(
            content: contentRelay.asDriver(),
            isLoading: loadingRelay.asDriver(),
            errorMessage: errorRelay.asSignal()
        )
    }

    private static func makeContent(_ detail: SentInvitationDetail) -> SentInvitationDetailContent {
        let formatter = ISO8601DateFormatter()
        let date = formatter.date(from: detail.startsAt)
        let dateText = date.map(Self.dateFormatter.string) ?? detail.startsAt
        return SentInvitationDetailContent(
            title: detail.title,
            summary: "\(dateText) · \(detail.city) · \(detail.capacity) personas",
            people: detail.invitees.map {
                SentInvitationPersonContent(
                    name: $0.name ?? "Miembro de MoKi",
                    status: Self.statusText($0.status)
                )
            }
        )
    }

    private static func statusText(_ status: String) -> String {
        switch status {
        case "accepted": return "Aceptada"
        case "declined": return "Rechazada"
        default: return "Esperando respuesta"
        }
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_MX")
        formatter.dateFormat = "EEE, d MMM · HH:mm"
        return formatter
    }()
}
