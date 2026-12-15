import Foundation

struct AppleAuthorizationInput {
    let identityToken: Data
    let authorizationCode: Data
    let userIdentifier: String
    let credentialEmail: String?
    let fullName: String?
}

struct AppleLoginSubmission {
    let identityToken: String
    let authorizationCode: String
    let appleSubject: String
    let email: String?
    let fullName: String?
}

protocol AppleIdentityTokenDecoding {
    func decode(_ input: AppleAuthorizationInput) throws -> AppleLoginSubmission
}

enum AppleIdentityTokenError: LocalizedError {
    case invalidEncoding
    case invalidToken
    case identityMismatch

    var errorDescription: String? {
        switch self {
        case .invalidEncoding:
            return "Apple devolvió un token de identidad ilegible. Inténtalo de nuevo."
        case .invalidToken:
            return "Apple devolvió un token de identidad no válido. Inténtalo de nuevo."
        case .identityMismatch:
            return "No se pudo confirmar la identidad de Apple. Inténtalo de nuevo."
        }
    }
}

final class AppleIdentityTokenDecoder: AppleIdentityTokenDecoding {
    private struct Claims: Decodable {
        let sub: String
        let email: String?
    }

    func decode(_ input: AppleAuthorizationInput) throws -> AppleLoginSubmission {
        guard let token = String(data: input.identityToken, encoding: .utf8),
              let authorizationCode = String(data: input.authorizationCode, encoding: .utf8),
              !authorizationCode.isEmpty
        else {
            throw AppleIdentityTokenError.invalidEncoding
        }
        let segments = token.split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count == 3,
              let payloadData = Self.base64URLData(from: String(segments[1])),
              let claims = try? JSONDecoder().decode(Claims.self, from: payloadData),
              !claims.sub.isEmpty
        else {
            throw AppleIdentityTokenError.invalidToken
        }
        guard claims.sub == input.userIdentifier else {
            throw AppleIdentityTokenError.identityMismatch
        }

        return AppleLoginSubmission(
            identityToken: token,
            authorizationCode: authorizationCode,
            appleSubject: claims.sub,
            email: claims.email ?? input.credentialEmail,
            fullName: input.fullName
        )
    }

    private static func base64URLData(from value: String) -> Data? {
        var base64 = value
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder != 0 {
            base64.append(String(repeating: "=", count: 4 - remainder))
        }
        return Data(base64Encoded: base64)
    }
}
