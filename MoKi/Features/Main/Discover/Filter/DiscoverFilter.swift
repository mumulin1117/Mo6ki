import Foundation

struct DiscoverFilter: Equatable {
    enum DatePreset: String, CaseIterable {
        case any
        case today
        case thisWeekend
        case custom

        var title: String {
            switch self {
            case .any: return "Cualquier fecha"
            case .today: return "Hoy"
            case .thisWeekend: return "Este fin de semana"
            case .custom: return "Elegir fecha"
            }
        }
    }

    enum TimePreset: String, CaseIterable {
        case any
        case earlyEvening
        case primeEvening
        case late

        var title: String {
            switch self {
            case .any: return "Cualquier hora"
            case .earlyEvening: return "5–7 p. m."
            case .primeEvening: return "7–9 p. m."
            case .late: return "9 p. m. o más tarde"
            }
        }
    }

    var cityCode: String
    var datePreset: DatePreset = .any
    var customDate: Date?
    var timePreset: TimePreset = .any
    var mealPriceCode: String?
    var usesCustomPriceRange = false
    var customPriceMinimum = 20
    var customPriceMaximum = 60
    var dietaryCodes: Set<String> = []
    var interestCodes: Set<String> = []
    var socialCodes: Set<String> = []

    var hasRefinements: Bool {
        datePreset != .any
            || timePreset != .any
            || mealPriceCode != nil
            || usesCustomPriceRange
            || !dietaryCodes.isEmpty
            || !interestCodes.isEmpty
            || !socialCodes.isEmpty
    }

    func makePlanQuery(
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> DiscoverPlanQuery {
        let dateBounds = makeDateBounds(now: now, calendar: calendar)
        let timeBounds: (Int?, Int?)
        switch timePreset {
        case .any:
            timeBounds = (nil, nil)
        case .earlyEvening:
            timeBounds = (17, 19)
        case .primeEvening:
            timeBounds = (19, 21)
        case .late:
            timeBounds = (21, nil)
        }
        let price = makePriceQuery()
        return DiscoverPlanQuery(
            cityCode: cityCode,
            startsAtFrom: dateBounds.from.map(Self.iso8601Formatter.string),
            startsAtBefore: dateBounds.before.map(Self.iso8601Formatter.string),
            weekdays: dateBounds.weekdays,
            startHourFrom: timeBounds.0,
            startHourBefore: timeBounds.1,
            timeZone: calendar.timeZone.identifier,
            priceMinimum: price.minimum,
            priceMaximum: price.maximum,
            priceMatchMode: price.mode,
            currencyCode: price.currencyCode,
            interestCodes: interestCodes.sorted(),
            dietaryCodes: dietaryCodes.sorted(),
            socialCodes: socialCodes.sorted()
        )
    }

    private func makeDateBounds(
        now: Date,
        calendar: Calendar
    ) -> (from: Date?, before: Date?, weekdays: [Int]) {
        switch datePreset {
        case .any:
            return (nil, nil, [])
        case .today:
            let start = calendar.startOfDay(for: now)
            return (start, calendar.date(byAdding: .day, value: 1, to: start), [])
        case .thisWeekend:
            let start = calendar.startOfDay(for: now)
            return (
                start,
                calendar.date(byAdding: .day, value: 7, to: start),
                [5, 6, 7]
            )
        case .custom:
            guard let customDate else { return (nil, nil, []) }
            let start = calendar.startOfDay(for: customDate)
            return (start, calendar.date(byAdding: .day, value: 1, to: start), [])
        }
    }

    private func makePriceQuery() -> (
        minimum: String?,
        maximum: String?,
        mode: DiscoverPlanQuery.PriceMatchMode?,
        currencyCode: String?
    ) {
        if usesCustomPriceRange {
            return (
                String(customPriceMinimum),
                String(customPriceMaximum),
                .contained,
                "USD"
            )
        }
        guard let mealPriceCode else { return (nil, nil, nil, nil) }
        let components = mealPriceCode.split(separator: "_").map(String.init)
        guard
            components.count >= 3,
            Int(components[components.count - 2]) != nil,
            Int(components[components.count - 1]) != nil
        else {
            return (nil, nil, nil, nil)
        }
        return (
            components[components.count - 2],
            components[components.count - 1],
            .overlap,
            components[0].uppercased()
        )
    }

    private static let iso8601Formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()
}
