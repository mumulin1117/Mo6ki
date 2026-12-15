import Foundation
import RxCocoa
import RxSwift

struct UserActionSubject: Equatable {
    let businessID: Int
    let name: String
    let avatarURL: URL?
    let isFriend: Bool
}

enum UserActionSheetResult: Equatable {
    case cancelled
    case requestReport
    case requestRemoveFriend
    case requestBlock
}

final class UserActionSheetViewModel {
    enum Action: Equatable { case report, removeFriend, block }

    struct Input {
        let closeTapped: Observable<Void>
        let actionTapped: Observable<Action>
    }

    struct Output {
        let subject: Driver<UserActionSubject>
        let isLoading: Driver<Bool>
        let errorMessage: Signal<String>
        let result: Signal<UserActionSheetResult>
    }

    private let subject: UserActionSubject
    private let repository: FriendsRepositoryType

    init(subject: UserActionSubject, repository: FriendsRepositoryType) {
        self.subject = subject
        self.repository = repository
    }

    func transform(input: Input) -> Output {
        let selection = input.actionTapped.compactMap { action -> UserActionSheetResult? in
            switch action {
            case .report: return .requestReport
            case .removeFriend: return .requestRemoveFriend
            case .block: return .requestBlock
            }
        }
        return Output(
            subject: .just(subject),
            isLoading: .just(false),
            errorMessage: .empty(),
            result: Observable.merge(
                input.closeTapped.map { .cancelled },
                selection
            ).asSignal(onErrorSignalWith: .empty())
        )
    }
}
