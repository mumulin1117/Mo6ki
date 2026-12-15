import RxSwift

protocol FriendsRefreshStoring: AnyObject {
    var refreshRequested: Observable<Void> { get }
    func requestRefresh()
}

final class FriendsRefreshStore: FriendsRefreshStoring {
    private let refreshRelay = PublishSubject<Void>()

    var refreshRequested: Observable<Void> {
        refreshRelay.asObservable()
    }

    func requestRefresh() {
        refreshRelay.onNext(())
    }
}
