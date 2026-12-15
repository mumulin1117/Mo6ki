import Foundation
import RxCocoa
import RxSwift

enum CallRoute: Equatable {
    case end
}

final class CallViewModel {
    struct Input {
        let load: Observable<Void>
        let microphoneTapped: Observable<Void>
        let cameraTapped: Observable<Void>
        let switchCameraTapped: Observable<Void>
        let endTapped: Observable<Void>
    }

    struct Output {
        let subject: Driver<UserActionSubject>
        let isMicrophoneMuted: Driver<Bool>
        let isCameraEnabled: Driver<Bool>
        let statusText: Driver<String>
        let errorMessage: Signal<String>
        let route: Signal<CallRoute>
    }

    private let subject: UserActionSubject
    private let repository: ChatRepositoryType
    private let permissionAuthorizer: MediaPermissionAuthorizing
    private let disposeBag = DisposeBag()

    init(
        subject: UserActionSubject,
        repository: ChatRepositoryType,
        permissionAuthorizer: MediaPermissionAuthorizing
    ) {
        self.subject = subject
        self.repository = repository
        self.permissionAuthorizer = permissionAuthorizer
    }

    func transform(input: Input) -> Output {
        let errorMessage = PublishRelay<String>()
        let statusText = BehaviorRelay(value: "Preparando videollamada…")
        input.load
            .take(1)
            .flatMapFirst { [permissionAuthorizer] in
                permissionAuthorizer.requestVideoCallAccess().asObservable()
            }
            .filter { isGranted in
                if !isGranted {
                    statusText.accept("Permisos necesarios")
                    errorMessage.accept(
                        "Permite el acceso a la cámara y al micrófono desde Configuración para iniciar una videollamada."
                    )
                }
                return isGranted
            }
            .do(onNext: { [repository] _ in
                repository.start()
                statusText.accept("Llamando…")
            })
            .flatMapFirst { [repository, subject] _ in
                repository.refreshConversations()
                    .andThen(repository.conversations.take(1))
                    .catch { _ in repository.conversations.take(1) }
                    .map { conversations in
                        conversations.first(where: {
                            $0.businessID == subject.businessID
                        })?.id
                    }
            }
            .flatMapFirst { [repository, subject] conversationID in
                repository.sendMessage(
                    clientMessageID: UUID(),
                    conversationID: conversationID,
                    recipientBusinessID: conversationID == nil ? subject.businessID : nil,
                    body: ChatMessageContent.videoCallRequestBody
                )
                .andThen(Observable.just(()))
                .catch { error in
                    errorMessage.accept(error.localizedDescription)
                    return .empty()
                }
            }
            .subscribe()
            .disposed(by: disposeBag)

        let isMicrophoneMuted = input.microphoneTapped
            .scan(false) { isMuted, _ in !isMuted }
            .startWith(false)
            .share(replay: 1, scope: .whileConnected)
        let isCameraEnabled = input.cameraTapped
            .scan(true) { isEnabled, _ in !isEnabled }
            .startWith(true)
            .share(replay: 1, scope: .whileConnected)
        return Output(
            subject: .just(subject),
            isMicrophoneMuted: isMicrophoneMuted.asDriver(onErrorJustReturn: false),
            isCameraEnabled: isCameraEnabled.asDriver(onErrorJustReturn: true),
            statusText: statusText.asDriver(),
            errorMessage: errorMessage.asSignal(),
            route: input.endTapped
                .map { .end }
                .asSignal(onErrorSignalWith: .empty())
        )
    }
}
