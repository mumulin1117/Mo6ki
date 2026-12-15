import RxSwift

protocol CoinRefreshStoring: AnyObject {
    var refresh: Observable<Void> { get }
    func notifyPurchaseCompleted()
}

final class CoinRefreshStore: CoinRefreshStoring {
    private let refreshSubject = PublishSubject<Void>()

    var refresh: Observable<Void> {
        refreshSubject.asObservable()
    }

    func notifyPurchaseCompleted() {
        refreshSubject.onNext(())
    }
}

