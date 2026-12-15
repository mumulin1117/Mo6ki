import RxCocoa
import RxSwift

struct LocationPickerOption: Equatable {
    let location: DiscoverLocation
    let isSelected: Bool
}

enum LocationPickerRoute {
    case cancel
    case selected(DiscoverLocation)
}

final class LocationPickerViewModel {
    struct Input {
        let locationSelected: Observable<DiscoverLocation>
        let closeTapped: Observable<Void>
    }

    struct Output {
        let options: Driver<[LocationPickerOption]>
        let route: Signal<LocationPickerRoute>
    }

    private let locations: [DiscoverLocation]
    private let selectedLocation: DiscoverLocation?

    init(
        locations: [DiscoverLocation],
        selectedLocation: DiscoverLocation?
    ) {
        self.locations = locations
        self.selectedLocation = selectedLocation
    }

    func transform(input: Input) -> Output {
        let options = locations.map { location in
            LocationPickerOption(
                location: location,
                isSelected: location == selectedLocation
            )
        }
        let route = Observable.merge(
            input.closeTapped.map { LocationPickerRoute.cancel },
            input.locationSelected.map { LocationPickerRoute.selected($0) }
        )

        return Output(
            options: .just(options),
            route: route.asSignal(onErrorSignalWith: .empty())
        )
    }
}
