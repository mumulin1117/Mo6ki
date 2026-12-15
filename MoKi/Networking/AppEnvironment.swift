import Foundation

enum AppEnvironment {
    static let websiteURL = URL(string: "https://www.mo6kiburst.site")!
    static let privacyPolicyURL = websiteURL.appendingPathComponent("privacy.html")
    static let termsOfUseURL = websiteURL.appendingPathComponent("terms.html")

    static var apiBaseURL: URL {
        guard
            let value = Bundle.main.object(forInfoDictionaryKey: "MOKIAPIBaseURL") as? String,
            let url = URL(string: value)
        else {
            return URL(string: "https://api.example.invalid")!
        }
        return url
    }
}
