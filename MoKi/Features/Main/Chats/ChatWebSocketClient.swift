import Foundation
import RxRelay
import RxSwift

enum ChatWebSocketState: Equatable {
    case disconnected
    case connecting
    case connected
}

protocol ChatWebSocketClientType: AnyObject {
    var events: Observable<ChatSocketEvent> { get }
    var errors: Observable<ChatSocketErrorEvent> { get }
    var state: Observable<ChatWebSocketState> { get }
    func connect()
    func disconnect()
    func send(_ command: ChatSocketCommand) -> Completable
}

final class ChatWebSocketClient: ChatWebSocketClientType {
    private let tokenStore: AuthTokenProviding
    private let session: URLSession
    private let eventsRelay = PublishRelay<ChatSocketEvent>()
    private let errorsRelay = PublishRelay<ChatSocketErrorEvent>()
    private let stateRelay = BehaviorRelay<ChatWebSocketState>(value: .disconnected)
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()
    private var task: URLSessionWebSocketTask?
    private var shouldReconnect = false
    private var reconnectWorkItem: DispatchWorkItem?

    var events: Observable<ChatSocketEvent> { eventsRelay.asObservable() }
    var errors: Observable<ChatSocketErrorEvent> { errorsRelay.asObservable() }
    var state: Observable<ChatWebSocketState> { stateRelay.distinctUntilChanged() }

    init(
        tokenStore: AuthTokenProviding,
        session: URLSession = .shared
    ) {
        self.tokenStore = tokenStore
        self.session = session
    }

    func connect() {
        guard task == nil, let token = tokenStore.token else { return }
        guard let url = Self.webSocketURL else { return }
        shouldReconnect = true
        stateRelay.accept(.connecting)
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let task = session.webSocketTask(with: request)
        self.task = task
        task.resume()
        receiveNextMessage(from: task)
    }

    func disconnect() {
        shouldReconnect = false
        reconnectWorkItem?.cancel()
        reconnectWorkItem = nil
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        stateRelay.accept(.disconnected)
    }

    func send(_ command: ChatSocketCommand) -> Completable {
        Completable.create { [weak self] observer in
            guard let self = self else {
                observer(.error(ChatWebSocketError.notConnected))
                return Disposables.create()
            }
            self.connect()
            guard let task = self.task else {
                observer(.error(ChatWebSocketError.notConnected))
                return Disposables.create()
            }
            do {
                let data = try self.encoder.encode(command)
                guard let json = String(data: data, encoding: .utf8) else {
                    throw ChatWebSocketError.invalidPayload
                }
                task.send(.string(json)) { [weak self] error in
                    guard let self = self else { return }
                    if let error {
                        self.handleDisconnect(task)
                        observer(.error(error))
                    } else {
                        self.stateRelay.accept(.connected)
                        observer(.completed)
                    }
                }
            } catch {
                observer(.error(error))
            }
            return Disposables.create()
        }
    }

    private func receiveNextMessage(from task: URLSessionWebSocketTask) {
        task.receive { [weak self] result in
            guard let self = self else { return }
            switch result {
            case let .success(message):
                self.stateRelay.accept(.connected)
                self.handle(message)
                self.receiveNextMessage(from: task)
            case .failure:
                self.handleDisconnect(task)
            }
        }
    }

    private func handle(_ message: URLSessionWebSocketTask.Message) {
        let data: Data?
        switch message {
        case let .string(json):
            data = json.data(using: .utf8)
        case let .data(messageData):
            data = messageData
        @unknown default:
            data = nil
        }
        guard let data else { return }
        if let event = try? decoder.decode(ChatSocketEvent.self, from: data) {
            eventsRelay.accept(event)
        } else if let error = try? decoder.decode(ChatSocketErrorEvent.self, from: data) {
            errorsRelay.accept(error)
        }
    }

    private func handleDisconnect(_ disconnectedTask: URLSessionWebSocketTask) {
        guard task === disconnectedTask else { return }
        task = nil
        stateRelay.accept(.disconnected)
        guard shouldReconnect else { return }
        reconnectWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.reconnectWorkItem = nil
            self.connect()
        }
        reconnectWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: workItem)
    }

    private static var webSocketURL: URL? {
        guard var components = URLComponents(
            url: AppEnvironment.apiBaseURL,
            resolvingAgainstBaseURL: false
        ) else { return nil }
        components.scheme = components.scheme == "https" ? "wss" : "ws"
        components.path = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        components.path = "/\(components.path)/chats/ws"
            .replacingOccurrences(of: "//", with: "/")
        return components.url
    }
}

private enum ChatWebSocketError: LocalizedError {
    case notConnected
    case invalidPayload

    var errorDescription: String? {
        switch self {
        case .notConnected:
            return "No se pudo conectar al chat. Inténtalo de nuevo."
        case .invalidPayload:
            return "No se pudo preparar el mensaje. Inténtalo de nuevo."
        }
    }
}
