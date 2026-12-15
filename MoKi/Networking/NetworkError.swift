import Foundation
import Moya

enum NetworkError: LocalizedError {
    case transport(Error)
    case server(statusCode: Int, message: String)
    case decoding(Error)
    case unknown

    var errorDescription: String? {
        switch self {
        case let .transport(error), let .decoding(error):
            return error.localizedDescription
        case let .server(_, message):
            return message
        case .unknown:
            return "Ocurrió un error de red desconocido."
        }
    }

    static func map(_ error: Error) -> NetworkError {
        if let networkError = error as? NetworkError { return networkError }
        guard let moyaError = error as? MoyaError else { return .transport(error) }

        switch moyaError {
        case let .statusCode(response):
            let message = (try? response.map(ServerErrorResponse.self).detail)
                ?? HTTPURLResponse.localizedString(forStatusCode: response.statusCode)
            return .server(statusCode: response.statusCode, message: message)
        case let .objectMapping(error, _), let .encodableMapping(error), let .parameterEncoding(error):
            return .decoding(error)
        case .jsonMapping, .stringMapping, .imageMapping:
            return .decoding(moyaError)
        case let .underlying(error, _):
            return .transport(error)
        default:
            return .unknown
        }
    }
}

nonisolated private struct ServerErrorResponse: Decodable {
    let detail: String?
}
