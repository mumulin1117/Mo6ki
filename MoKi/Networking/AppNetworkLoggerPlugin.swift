import Foundation
import Alamofire
import Moya

struct AppNetworkLoggerPlugin: PluginType {
    func willSend(_ request: RequestType, target: TargetType) {
        guard let urlRequest = request.request else {
            print("\n❌ REQUEST\nMethod: \(target.method.rawValue)\nURL: invalid\nJSON:\nnull\n")
            return
        }

        let method = urlRequest.httpMethod ?? target.method.rawValue
        let url = urlRequest.url?.absoluteString ?? "invalid"
        let body = formattedJSON(from: urlRequest.httpBody)
        print("\n🚀 REQUEST\nMethod: \(method)\nURL: \(url)\nJSON:\n\(body)\n")
    }

    func didReceive(_ result: Result<Response, MoyaError>, target: TargetType) {
        switch result {
        case let .success(response):
            printResponse(response, target: target)
        case let .failure(error):
            if let response = error.response {
                printResponse(response, target: target)
            } else {
                let errorBody = formattedJSON(object: ["error": error.localizedDescription])
                print(
                    "\n❌ RESPONSE\nMethod: \(target.method.rawValue)\nURL: \(targetURL(target))\nJSON:\n\(errorBody)\n"
                )
            }
        }
    }

    private func printResponse(_ response: Response, target: TargetType) {
        let marker = (200..<300).contains(response.statusCode) ? "✅" : "❌"
        let method = response.request?.httpMethod ?? target.method.rawValue
        let url = response.request?.url?.absoluteString ?? targetURL(target)
        let body = formattedJSON(from: response.data)
        print(
            "\n\(marker) RESPONSE\nMethod: \(method)\nURL: \(url)\nStatus: \(response.statusCode)\nJSON:\n\(body)\n"
        )
    }

    private func formattedJSON(from data: Data?) -> String {
        guard let data, !data.isEmpty else { return "null" }

        guard let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else {
            let rawValue = String(data: data, encoding: .utf8) ?? data.base64EncodedString()
            return formattedJSON(object: ["raw": rawValue])
        }
        return formattedJSON(object: object)
    }

    private func formattedJSON(object: Any) -> String {
        guard
            let data = try? JSONSerialization.data(
                withJSONObject: object,
                options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes, .fragmentsAllowed]
            ),
            let value = String(data: data, encoding: .utf8)
        else {
            return "null"
        }
        return value
    }

    private func targetURL(_ target: TargetType) -> String {
        let path = target.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return target.baseURL.appendingPathComponent(path).absoluteString
    }
}
