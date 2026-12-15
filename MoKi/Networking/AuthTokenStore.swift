import Foundation

protocol AuthTokenProviding: AnyObject {
    var token: String? { get }
}

protocol AuthTokenStoring: AuthTokenProviding {
    var isAuthenticated: Bool { get }
    func save(_ token: String)
    func clear()
}

final class AuthTokenStore: AuthTokenStoring {

    private let defaults: UserDefaults
    private let tokenKey = "moki.authToken"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var token: String? {
        guard let value = defaults.string(forKey: tokenKey) else { return nil }
        let normalizedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return normalizedValue.isEmpty ? nil : normalizedValue
    }

    var isAuthenticated: Bool {
        guard let token else { return false }
        return !token.isEmpty
    }

    func save(_ token: String) {
        let normalizedToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedToken.isEmpty else {
            clear()
            return
        }
        defaults.set(normalizedToken, forKey: tokenKey)
    }

    func clear() {
        defaults.removeObject(forKey: tokenKey)
    }
}
