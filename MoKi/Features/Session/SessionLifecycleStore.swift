import RxCocoa
import RxSwift

protocol SessionLifecycleStoring: AnyObject {
    var invalidated: Observable<Void> { get }
    func invalidate()
}

final class SessionLifecycleStore: SessionLifecycleStoring {
    private let invalidatedRelay = PublishRelay<Void>()

    var invalidated: Observable<Void> {
        invalidatedRelay.asObservable()
    }

    func invalidate() {
        invalidatedRelay.accept(())
    }
}
