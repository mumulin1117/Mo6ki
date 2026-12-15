import UIKit
import SnapKit
import RxCocoa
import RxSwift

final class DateSelectionCalendarView: UIView {
    private let calendar: Calendar
    private let monthFormatter: DateFormatter
    private let selectedDateFormatter: DateFormatter
    private let selectedDatePrefix: String
    private let selectionRelay = PublishRelay<Date>()
    private let monthLabel = UILabel()
    private let previousButton = DateSelectionCalendarView.makeNavigationButton(
        assetName: "birth_date_year_previous",
        accessibilityLabel: "Mes anterior"
    )
    private let nextButton = DateSelectionCalendarView.makeNavigationButton(
        assetName: "birth_date_year_next",
        accessibilityLabel: "Mes siguiente"
    )
    private let gridStack = UIStackView()
    private let selectedDateLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 15, weight: .regular)
        return label
    }()

    private var displayedMonth: Date
    private var selectedDate: Date
    private var minimumDate: Date?
    private var maximumDate: Date?

    var dateSelected: Observable<Date> { selectionRelay.asObservable() }

    init(
        calendar providedCalendar: Calendar? = nil,
        selectedDate: Date = Date(),
        minimumDate: Date? = Date(),
        maximumDate: Date? = nil,
        monthDateFormat: String = "MMMM yyyy",
        selectedDateFormat: String = "yyyy-MM-dd",
        selectedDatePrefix: String = "Seleccionado:"
    ) {
        var calendar = providedCalendar ?? Calendar(identifier: .gregorian)
        if providedCalendar == nil {
            calendar.locale = Locale(identifier: "es_MX")
            calendar.timeZone = .current
        }
        self.calendar = calendar
        self.minimumDate = minimumDate.map(calendar.startOfDay(for:))
        self.maximumDate = maximumDate.map(calendar.startOfDay(for:))
        let normalizedSelection = calendar.startOfDay(for: selectedDate)
        let lowerClampedSelection = self.minimumDate.map { max(normalizedSelection, $0) }
            ?? normalizedSelection
        self.selectedDate = self.maximumDate.map { min(lowerClampedSelection, $0) }
            ?? lowerClampedSelection
        displayedMonth = calendar.dateInterval(of: .month, for: self.selectedDate)?.start
            ?? self.selectedDate
        self.selectedDatePrefix = selectedDatePrefix

        let monthFormatter = DateFormatter()
        monthFormatter.calendar = calendar
        monthFormatter.locale = calendar.locale
        monthFormatter.timeZone = calendar.timeZone
        monthFormatter.dateFormat = monthDateFormat
        self.monthFormatter = monthFormatter

        let selectedDateFormatter = DateFormatter()
        selectedDateFormatter.calendar = calendar
        selectedDateFormatter.locale = calendar.locale
        selectedDateFormatter.timeZone = calendar.timeZone
        selectedDateFormatter.dateFormat = selectedDateFormat
        self.selectedDateFormatter = selectedDateFormatter
        super.init(frame: .zero)

        monthLabel.textColor = AppTheme.primaryText
        monthLabel.font = AppTheme.roundedFont(size: 20, weight: .bold)
        monthLabel.textAlignment = .center

        let headerStack = UIStackView(arrangedSubviews: [
            previousButton,
            monthLabel,
            nextButton
        ])
        headerStack.axis = .horizontal
        headerStack.alignment = .center
        headerStack.distribution = .equalCentering

        let weekdayStack = UIStackView(arrangedSubviews: calendar.veryShortWeekdaySymbols.map {
            let label = UILabel()
            label.text = $0
            label.textColor = AppTheme.secondaryText
            label.font = AppTheme.roundedFont(size: 14, weight: .medium)
            label.textAlignment = .center
            return label
        })
        weekdayStack.axis = .horizontal
        weekdayStack.alignment = .fill
        weekdayStack.distribution = .fillEqually

        gridStack.axis = .vertical
        gridStack.alignment = .fill
        gridStack.distribution = .fillEqually
        gridStack.spacing = 8

        let contentStack = UIStackView(arrangedSubviews: [
            headerStack,
            weekdayStack,
            gridStack,
            selectedDateLabel
        ])
        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 0
        contentStack.setCustomSpacing(18, after: headerStack)
        contentStack.setCustomSpacing(12, after: weekdayStack)
        contentStack.setCustomSpacing(24, after: gridStack)
        addSubview(contentStack)

        contentStack.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        previousButton.snp.makeConstraints { make in
            make.width.height.equalTo(44)
        }
        nextButton.snp.makeConstraints { make in
            make.width.height.equalTo(44)
        }
        weekdayStack.snp.makeConstraints { make in
            make.height.equalTo(20)
        }
        gridStack.snp.makeConstraints { make in
            make.height.equalTo(304)
        }

        previousButton.addTarget(self, action: #selector(showPreviousMonth), for: .touchUpInside)
        nextButton.addTarget(self, action: #selector(showNextMonth), for: .touchUpInside)
        rebuildDays()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    func update(selectedDate: Date) {
        let normalizedDate = clampedDate(selectedDate)
        guard normalizedDate != self.selectedDate else { return }
        self.selectedDate = normalizedDate
        displayedMonth = calendar.dateInterval(of: .month, for: normalizedDate)?.start
            ?? normalizedDate
        rebuildDays()
    }

    func update(minimumDate: Date?, maximumDate: Date?) {
        self.minimumDate = minimumDate.map(calendar.startOfDay(for:))
        self.maximumDate = maximumDate.map(calendar.startOfDay(for:))
        selectedDate = clampedDate(selectedDate)
        displayedMonth = calendar.dateInterval(of: .month, for: selectedDate)?.start
            ?? selectedDate
        rebuildDays()
    }

    @objc
    private func showPreviousMonth() {
        guard previousButton.isEnabled else { return }
        guard let month = calendar.date(byAdding: .month, value: -1, to: displayedMonth) else {
            return
        }
        displayedMonth = month
        rebuildDays()
    }

    @objc
    private func showNextMonth() {
        guard nextButton.isEnabled else { return }
        guard let month = calendar.date(byAdding: .month, value: 1, to: displayedMonth) else {
            return
        }
        displayedMonth = month
        rebuildDays()
    }

    @objc
    private func selectDay(_ sender: CalendarDayControl) {
        guard let date = calendar.date(byAdding: .day, value: sender.tag, to: displayedMonth) else {
            return
        }
        selectedDate = date
        rebuildDays()
        selectionRelay.accept(date)
    }

    private func rebuildDays() {
        monthLabel.text = monthFormatter.string(from: displayedMonth)
        selectedDateLabel.text = "\(selectedDatePrefix) \(selectedDateFormatter.string(from: selectedDate))"

        let minimumMonth = minimumDate.flatMap { calendar.dateInterval(of: .month, for: $0)?.start }
        let maximumMonth = maximumDate.flatMap { calendar.dateInterval(of: .month, for: $0)?.start }
        previousButton.isEnabled = minimumMonth.map { displayedMonth > $0 } ?? true
        previousButton.alpha = previousButton.isEnabled ? 1 : 0.28
        nextButton.isEnabled = maximumMonth.map { displayedMonth < $0 } ?? true
        nextButton.alpha = nextButton.isEnabled ? 1 : 0.28

        gridStack.arrangedSubviews.forEach { view in
            gridStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        let numberOfDays = calendar.range(of: .day, in: .month, for: displayedMonth)?.count ?? 0
        let weekday = calendar.component(.weekday, from: displayedMonth)
        let leadingEmptyDays = (weekday - calendar.firstWeekday + 7) % 7
        var dayOffset = -leadingEmptyDays

        for _ in 0..<6 {
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .fill
            row.distribution = .fillEqually
            for _ in 0..<7 {
                let control = CalendarDayControl()
                if dayOffset >= 0, dayOffset < numberOfDays,
                   let date = calendar.date(byAdding: .day, value: dayOffset, to: displayedMonth) {
                    let normalizedDate = calendar.startOfDay(for: date)
                    control.tag = dayOffset
                    control.update(
                        day: calendar.component(.day, from: date),
                        isEnabled: isDateWithinBounds(normalizedDate),
                        isToday: calendar.isDate(normalizedDate, inSameDayAs: Date()),
                        isSelected: calendar.isDate(normalizedDate, inSameDayAs: selectedDate)
                    )
                    control.addTarget(self, action: #selector(selectDay(_:)), for: .touchUpInside)
                } else {
                    control.update(day: nil, isEnabled: false, isToday: false, isSelected: false)
                }
                row.addArrangedSubview(control)
                dayOffset += 1
            }
            gridStack.addArrangedSubview(row)
        }
    }

    private func clampedDate(_ date: Date) -> Date {
        let normalizedDate = calendar.startOfDay(for: date)
        let lowerClampedDate = minimumDate.map { max(normalizedDate, $0) } ?? normalizedDate
        return maximumDate.map { min(lowerClampedDate, $0) } ?? lowerClampedDate
    }

    private func isDateWithinBounds(_ date: Date) -> Bool {
        let satisfiesMinimum = minimumDate.map { date >= $0 } ?? true
        let satisfiesMaximum = maximumDate.map { date <= $0 } ?? true
        return satisfiesMinimum && satisfiesMaximum
    }

    private static func makeNavigationButton(
        assetName: String,
        accessibilityLabel: String
    ) -> UIButton {
        let button = UIButton(type: .custom)
        button.setImage(
            UIImage(named: assetName)?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        button.imageView?.contentMode = .scaleAspectFit
        button.accessibilityLabel = accessibilityLabel
        return button
    }

}

private final class CalendarDayControl: UIControl {
    private let selectionView = UIView()
    private let gradientLayer = CAGradientLayer()
    private let dayLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        selectionView.isUserInteractionEnabled = false
        selectionView.layer.masksToBounds = true
        gradientLayer.colors = [AppTheme.gradientStart.cgColor, AppTheme.gradientEnd.cgColor]
        gradientLayer.startPoint = CGPoint(x: 0, y: 0.5)
        gradientLayer.endPoint = CGPoint(x: 1, y: 0.5)
        selectionView.layer.insertSublayer(gradientLayer, at: 0)

        dayLabel.textAlignment = .center
        dayLabel.font = AppTheme.roundedFont(size: 17, weight: .regular)
        selectionView.addSubview(dayLabel)
        addSubview(selectionView)
        selectionView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.height.equalTo(40)
        }
        dayLabel.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        selectionView.layer.cornerRadius = selectionView.bounds.height / 2
        gradientLayer.frame = selectionView.bounds
    }

    func update(day: Int?, isEnabled: Bool, isToday: Bool, isSelected: Bool) {
        dayLabel.text = day.map(String.init)
        self.isEnabled = isEnabled
        selectionView.isHidden = day == nil
        gradientLayer.isHidden = !isSelected
        selectionView.layer.borderWidth = isToday && !isSelected ? 1.5 : 0
        selectionView.layer.borderColor = AppTheme.accent.cgColor
        dayLabel.textColor = isSelected
            ? .white
            : (isEnabled ? AppTheme.primaryText : AppTheme.secondaryText.withAlphaComponent(0.32))
        dayLabel.font = AppTheme.roundedFont(
            size: 17,
            weight: isSelected ? .bold : .regular
        )
        accessibilityLabel = day.map(String.init)
        accessibilityTraits = isSelected ? [.button, .selected] : .button
    }
}
