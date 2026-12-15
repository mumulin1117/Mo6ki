import Foundation
import RxCocoa
import RxSwift

enum BirthDatePickerStep: Int, CaseIterable {
    case year
    case month
    case day

    var selectionTitle: String {
        switch self {
        case .year: return "Elegir año"
        case .month: return "Elegir mes"
        case .day: return "Elegir día"
        }
    }
}

struct BirthDateChoice: Equatable {
    let value: Int
    let title: String
    let isSelected: Bool
}

struct BirthDateGridState: Equatable {
    let choices: [BirthDateChoice]
    let columnCount: Int
    let itemSpacing: Double
}

enum BirthDatePickerRoute {
    case cancel
    case selected(Date)
}

final class BirthDatePickerViewModel {
    struct Input {
        let choiceSelected: Observable<Int>
        let stepSelected: Observable<BirthDatePickerStep>
        let previousYearPageTapped: Observable<Void>
        let nextYearPageTapped: Observable<Void>
        let nextTapped: Observable<Void>
        let cancelTapped: Observable<Void>
    }

    struct Output {
        let step: Driver<BirthDatePickerStep>
        let formattedDate: Driver<String>
        let yearText: Driver<String>
        let monthText: Driver<String>
        let dayText: Driver<String>
        let sectionTitle: Driver<String>
        let gridState: Driver<BirthDateGridState>
        let yearRange: Driver<String>
        let canShowOlderYears: Driver<Bool>
        let canShowNewerYears: Driver<Bool>
        let actionTitle: Driver<String>
        let route: Signal<BirthDatePickerRoute>
    }

    private static let yearsPerPage = 12

    private let calendar: Calendar
    private let availableYears: [Int]
    private let minimumComponents: DateComponents
    private let maximumComponents: DateComponents
    private let step = BehaviorRelay<BirthDatePickerStep>(value: .year)
    private let selectedYear: BehaviorRelay<Int>
    private let selectedMonth: BehaviorRelay<Int>
    private let selectedDay: BehaviorRelay<Int>
    private let yearPage: BehaviorRelay<Int>
    private let route = PublishRelay<BirthDatePickerRoute>()
    private let disposeBag = DisposeBag()

    init(selectedDate: Date?) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        self.calendar = calendar

        let today = calendar.startOfDay(for: Date())
        let maximumDate = calendar.date(byAdding: .year, value: -18, to: today) ?? today
        let minimumDate = calendar.date(byAdding: .year, value: -120, to: today) ?? maximumDate
        let boundedDate = min(max(selectedDate ?? maximumDate, minimumDate), maximumDate)
        let components = calendar.dateComponents([.year, .month, .day], from: boundedDate)
        let maximumYear = calendar.component(.year, from: maximumDate)
        let minimumYear = calendar.component(.year, from: minimumDate)
        let years = Array(stride(from: maximumYear, through: minimumYear, by: -1))
        let year = components.year ?? maximumYear

        availableYears = years
        minimumComponents = calendar.dateComponents([.year, .month, .day], from: minimumDate)
        maximumComponents = calendar.dateComponents([.year, .month, .day], from: maximumDate)
        selectedYear = BehaviorRelay(value: year)
        selectedMonth = BehaviorRelay(value: components.month ?? 1)
        selectedDay = BehaviorRelay(value: components.day ?? 1)
        let initialPage = (years.firstIndex(of: year) ?? 0) / Self.yearsPerPage
        yearPage = BehaviorRelay(value: initialPage)
    }

    func transform(input: Input) -> Output {
        input.choiceSelected
            .withLatestFrom(step.asObservable()) { ($0, $1) }
            .subscribe(with: self, onNext: { owner, selection in
                owner.apply(selection: selection.0, for: selection.1)
            })
            .disposed(by: disposeBag)

        input.stepSelected
            .withLatestFrom(step.asObservable()) { ($0, $1) }
            .filter { $0.0 != $0.1 }
            .map(\.0)
            .bind(to: step)
            .disposed(by: disposeBag)

        input.previousYearPageTapped
            .subscribe(with: self, onNext: { owner, _ in
                owner.moveYearPage(by: 1)
            })
            .disposed(by: disposeBag)

        input.nextYearPageTapped
            .subscribe(with: self, onNext: { owner, _ in
                owner.moveYearPage(by: -1)
            })
            .disposed(by: disposeBag)

        input.nextTapped
            .withLatestFrom(step.asObservable())
            .subscribe(with: self, onNext: { owner, step in
                switch step {
                case .year:
                    owner.step.accept(.month)
                case .month:
                    owner.step.accept(.day)
                case .day:
                    owner.route.accept(.selected(owner.makeSelectedDate()))
                }
            })
            .disposed(by: disposeBag)

        input.cancelTapped
            .map { BirthDatePickerRoute.cancel }
            .bind(to: route)
            .disposed(by: disposeBag)

        let dateParts = Observable.combineLatest(
            selectedYear.asObservable(),
            selectedMonth.asObservable(),
            selectedDay.asObservable()
        )
        .share(replay: 1, scope: .whileConnected)

        let gridState = Observable.combineLatest(
            step.asObservable(),
            dateParts,
            yearPage.asObservable()
        ) { [availableYears, minimumComponents, maximumComponents] step, dateParts, page -> BirthDateGridState in
            let (year, month, day) = dateParts
            let choices: [BirthDateChoice]
            switch step {
            case .year:
                let start = page * Self.yearsPerPage
                let end = min(start + Self.yearsPerPage, availableYears.count)
                choices = start < end
                    ? availableYears[start..<end].map {
                        BirthDateChoice(value: $0, title: String($0), isSelected: $0 == year)
                    }
                    : []
            case .month:
                let minimumMonth = year == minimumComponents.year ? minimumComponents.month ?? 1 : 1
                let maximumMonth = year == maximumComponents.year ? maximumComponents.month ?? 12 : 12
                choices = (minimumMonth...maximumMonth).map {
                    BirthDateChoice(
                        value: $0,
                        title: Self.shortMonthSymbols[$0 - 1],
                        isSelected: $0 == month
                    )
                }
            case .day:
                let dayCount = Self.numberOfDays(in: month, year: year)
                let minimumDay = year == minimumComponents.year && month == minimumComponents.month
                    ? minimumComponents.day ?? 1
                    : 1
                let maximumDay = year == maximumComponents.year && month == maximumComponents.month
                    ? min(maximumComponents.day ?? dayCount, dayCount)
                    : dayCount
                choices = (minimumDay...maximumDay).map {
                    BirthDateChoice(value: $0, title: String($0), isSelected: $0 == day)
                }
            }
            return BirthDateGridState(
                choices: choices,
                columnCount: step == .day ? 7 : 3,
                itemSpacing: step == .day ? 2 : 5
            )
        }

        let yearRange = yearPage
            .map { [availableYears] page -> String in
                let start = page * Self.yearsPerPage
                let end = min(start + Self.yearsPerPage, availableYears.count)
                guard start < end else { return "" }
                let pageYears = availableYears[start..<end]
                guard let newest = pageYears.first, let oldest = pageYears.last else { return "" }
                return "\(oldest)–\(newest)"
            }

        let maximumPage = max(0, (availableYears.count - 1) / Self.yearsPerPage)
        let calendar = calendar
        return Output(
            step: step.asDriver(),
            formattedDate: dateParts
                .map {
                    Self.displayDateFormatter.string(
                        from: Self.makeDate(calendar: calendar, year: $0.0, month: $0.1, day: $0.2)
                    )
                }
                .asDriver(onErrorJustReturn: ""),
            yearText: selectedYear.map { String($0) }.asDriver(onErrorJustReturn: ""),
            monthText: selectedMonth
                .map { Self.shortMonthSymbols[$0 - 1] }
                .asDriver(onErrorJustReturn: ""),
            dayText: selectedDay.map { String($0) }.asDriver(onErrorJustReturn: ""),
            sectionTitle: step
                .map(\.selectionTitle)
                .asDriver(onErrorJustReturn: "Elegir año"),
            gridState: gridState.asDriver(
                onErrorJustReturn: BirthDateGridState(
                    choices: [],
                    columnCount: 3,
                    itemSpacing: 5
                )
            ),
            yearRange: yearRange.asDriver(onErrorJustReturn: ""),
            canShowOlderYears: yearPage.map { $0 < maximumPage }.asDriver(onErrorJustReturn: false),
            canShowNewerYears: yearPage.map { $0 > 0 }.asDriver(onErrorJustReturn: false),
            actionTitle: step
                .map { step in
                    switch step {
                    case .year: return "Siguiente: mes"
                    case .month: return "Siguiente: día"
                    case .day: return "Confirmar fecha de nacimiento"
                    }
                }
                .asDriver(onErrorJustReturn: "Siguiente: mes"),
            route: route.asSignal()
        )
    }

    private func apply(selection: Int, for step: BirthDatePickerStep) {
        switch step {
        case .year:
            selectedYear.accept(selection)
            clampSelectedMonth()
            clampSelectedDay()
        case .month:
            selectedMonth.accept(selection)
            clampSelectedDay()
        case .day:
            selectedDay.accept(selection)
        }
    }

    private func moveYearPage(by offset: Int) {
        let maximumPage = max(0, (availableYears.count - 1) / Self.yearsPerPage)
        yearPage.accept(min(max(yearPage.value + offset, 0), maximumPage))
    }

    private func clampSelectedDay() {
        let year = selectedYear.value
        let month = selectedMonth.value
        let dayCount = Self.numberOfDays(in: month, year: year)
        let minimumDay = year == minimumComponents.year && month == minimumComponents.month
            ? minimumComponents.day ?? 1
            : 1
        let maximumDay = year == maximumComponents.year && month == maximumComponents.month
            ? min(maximumComponents.day ?? dayCount, dayCount)
            : dayCount
        selectedDay.accept(min(max(selectedDay.value, minimumDay), maximumDay))
    }

    private func clampSelectedMonth() {
        let year = selectedYear.value
        let minimumMonth = year == minimumComponents.year ? minimumComponents.month ?? 1 : 1
        let maximumMonth = year == maximumComponents.year ? maximumComponents.month ?? 12 : 12
        selectedMonth.accept(min(max(selectedMonth.value, minimumMonth), maximumMonth))
    }

    private func makeSelectedDate() -> Date {
        Self.makeDate(
            calendar: calendar,
            year: selectedYear.value,
            month: selectedMonth.value,
            day: selectedDay.value
        )
    }

    private static func makeDate(
        calendar: Calendar,
        year: Int,
        month: Int,
        day: Int
    ) -> Date {
        calendar.date(from: DateComponents(
            calendar: calendar,
            timeZone: calendar.timeZone,
            year: year,
            month: month,
            day: day,
            hour: 12
        )) ?? Date()
    }

    private static func numberOfDays(in month: Int, year: Int) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let date = calendar.date(from: DateComponents(year: year, month: month, day: 1))
        return date.flatMap { calendar.range(of: .day, in: .month, for: $0)?.count } ?? 30
    }

    private static let shortMonthSymbols: [String] = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_MX")
        return formatter.shortMonthSymbols
    }()

    private static let displayDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_MX")
        formatter.setLocalizedDateFormatFromTemplate("d MMM yyyy")
        return formatter
    }()
}
