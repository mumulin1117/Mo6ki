import Foundation
import RxCocoa
import RxSwift

struct CoinActivityItem: Equatable {
    let id: String
    let title: String
    let dateText: String
    let amountText: String
    let isCredit: Bool
}

enum CoinActivityState: Equatable {
    case empty
    case records([CoinActivityItem])
}

final class CoinActivityViewModel {
    struct Input {
        let load: Observable<Void>
    }

    struct Output {
        let state: Driver<CoinActivityState>
        let isLoading: Driver<Bool>
        let errorMessage: Signal<String>
    }

    private let repository: CoinRepositoryType
    private let state = BehaviorRelay<CoinActivityState>(value: .empty)
    private let loading = BehaviorRelay(value: false)
    private let error = PublishRelay<String>()
    private let disposeBag = DisposeBag()

    init(repository: CoinRepositoryType) {
        self.repository = repository
    }

    func transform(input: Input) -> Output {
        input.load
            .withLatestFrom(loading.asObservable())
            .filter { !$0 }
            .flatMapLatest { [repository, loading, error] _ in
                repository.loadActivity()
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
            .map { records -> CoinActivityState in
                guard !records.isEmpty else { return .empty }
                return .records(records.map { record in
                    let title: String
                    switch record.kind {
                    case .purchase:
                        title = "Compra de monedas · \(record.amount) monedas"
                    case .gift:
                        let giftName = record.giftName ?? "Regalo"
                        let recipientName = record.recipientName ?? "alguien"
                        title = "\(giftName) para \(recipientName)"
                    }
                    return CoinActivityItem(
                        id: record.id,
                        title: title,
                        dateText: Self.dateText(from: record.createdAt),
                        amountText: record.amount > 0
                            ? "+\(record.amount)"
                            : String(record.amount),
                        isCredit: record.amount > 0
                    )
                })
            }
            .bind(to: state)
            .disposed(by: disposeBag)

        return Output(
            state: state.asDriver(),
            isLoading: loading.asDriver(),
            errorMessage: error.asSignal()
        )
    }

    private static func dateText(from value: String) -> String {
        guard let date = fractionalISO8601Formatter.date(from: value)
            ?? iso8601Formatter.date(from: value)
        else {
            return value
        }
        if Calendar.current.isDateInToday(date) {
            return "Hoy"
        }
        return displayDateFormatter.string(from: date)
    }

    private static let fractionalISO8601Formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let iso8601Formatter = ISO8601DateFormatter()

    private static let displayDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_MX")
        formatter.setLocalizedDateFormatFromTemplate("d MMM yyyy")
        return formatter
    }()
}

