import AuthenticationServices
import AVFoundation
import PhotosUI
import SafariServices
import UniformTypeIdentifiers
import WebKit

typealias WebReply = (Any?, String?) -> Void

enum BridgeError: LocalizedError {
    case invalid, busy, storage, pending, receipt

    var errorDescription: String? {
        switch self {
        case .invalid: return String(localized: "bridge.invalid")
        case .busy: return String(localized: "bridge.busy")
        case .storage: return String(localized: "bridge.storage")
        case .pending: return String(localized: "purchase.pending")
        case .receipt: return String(localized: "purchase.receipt")
        }
    }
}

final class SystemBridge: NSObject, WKScriptMessageHandlerWithReply {
    weak var presenter: UIViewController?
    // 与桌面名称和系统权限说明使用同一个应用语言，支持 iOS 的单独 App 语言设置。
    let language: String = {
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        if language.hasPrefix("zh-Hans") { return "zh-Hans" }
        if language.hasPrefix("es") { return "es" }
        return "en"
    }()

    // 只有包内页面使用回环来源，真机调试接口仍取编译时写入的 Mac 局域网地址。
    #if DEBUG && MOKI_LOCAL
    var localServerHost: String? {
        #if targetEnvironment(simulator)
        return "127.0.0.1"
        #else
        return Bundle.main.object(forInfoDictionaryKey: "MoKiLocalHost") as? String
        #endif
    }
    #endif
    let pageURL: URL? = {
        let path = "/.moki/\(UUID().uuidString)/index.html"
        #if DEBUG && MOKI_LOCAL
        return URL(string: "http://127.0.0.1:8001" + path)
        #else
        return URL(string: "https://data.mo6kiburst.site" + path)
        #endif
    }()
    private let storage = DeviceStorage()
    private let purchases = StoreKitService()
    private var authorization: ASAuthorizationController?
    private var appleReply: WebReply?
    private var photoReply: WebReply?
    private var useOriginal = false

    func accepts(_ url: URL?) -> Bool {
        guard let url, let pageURL else { return false }
        return url == pageURL
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler reply: @escaping WebReply) {
        // 只允许包内首页的主框架访问系统能力，不接受任意网址、文件、请求头或脚本。
        guard message.frameInfo.isMainFrame, accepts(message.frameInfo.request.url),
              let body = message.body as? [String: Any], body["version"] as? Int == 1,
              let method = body["method"] as? String, let params = body["params"] as? [String: Any] else {
            reply(nil, BridgeError.invalid.localizedDescription)
            return
        }
        do {
            switch method {
            case "loadSession":
                let enabled = Bundle.main.object(forInfoDictionaryKey: "MoKiAppleSignInEnabled") as? Bool ?? false
                reply(["token": try storage.load(), "appleEnabled": enabled], nil)
            case "saveSession":
                guard let token = params["token"] as? String else { throw BridgeError.invalid }
                try storage.save(token)
                reply(true, nil)
            case "loadDraft":
                reply(try storage.loadDraft(), nil)
            case "saveDraft":
                guard let draft = params["draft"] as? String else { throw BridgeError.invalid }
                try storage.saveDraft(draft)
                reply(true, nil)
            case "clearSession":
                try storage.clear()
                reply(true, nil)
            case "legacyData":
                reply(try storage.readLegacy(), nil)
            case "finishImport":
                storage.finishImport()
                reply(true, nil)
            case "appleCredential":
                guard Bundle.main.object(forInfoDictionaryKey: "MoKiAppleSignInEnabled") as? Bool == true,
                      let nonce = params["nonce"] as? String, nonce.utf8.count == 64 else {
                    throw BridgeError.invalid
                }
                try authorizeApple(nonce: nonce, reply)
            case "pickPhoto":
                guard let original = params["original"] as? Bool else { throw BridgeError.invalid }
                try selectPhoto(original: original, reply: reply)
            case "videoAccess":
                Task { @MainActor in
                    guard await AVCaptureDevice.requestAccess(for: .video) else {
                        reply(false, nil)
                        return
                    }
                    let granted = await AVCaptureDevice.requestAccess(for: .audio)
                    reply(granted, nil)
                }
            case "openDocument":
                guard let name = params["name"] as? String, ["terms", "privacy"].contains(name),
                      let url = URL(string: "https://www.mo6kiburst.site/\(name).html?lang=\(language)") else { throw BridgeError.invalid }
                guard let presenter, presenter.presentedViewController == nil else { throw BridgeError.busy }
                let safari = SFSafariViewController(url: url)
                safari.dismissButtonStyle = .close
                presenter.present(safari, animated: true)
                reply(true, nil)
            case "pendingPurchase", "buy", "finishPurchase":
                try purchases.handle(method, params: params, reply: reply)
            default: throw BridgeError.invalid
            }
        } catch {
            reply(nil, error.localizedDescription)
        }
    }
}

extension SystemBridge: ASAuthorizationControllerPresentationContextProviding, ASAuthorizationControllerDelegate {
    private func authorizeApple(nonce: String, _ reply: @escaping WebReply) throws {
        guard authorization == nil, presenter?.view.window != nil else { throw BridgeError.busy }
        appleReply = reply
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.nonce = nonce
        request.requestedScopes = [.fullName, .email]
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        authorization = controller
        controller.performRequests()
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        presenter?.view.window ?? ASPresentationAnchor()
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization result: ASAuthorization) {
        defer { appleReply = nil; authorization = nil }
        guard let credential = result.credential as? ASAuthorizationAppleIDCredential,
              let data = credential.identityToken, let token = String(data: data, encoding: .utf8),
              let codeData = credential.authorizationCode, let code = String(data: codeData, encoding: .utf8) else {
            appleReply?(nil, BridgeError.invalid.localizedDescription)
            return
        }
        var values = ["identityToken": token, "authorizationCode": code]
        if let name = credential.fullName { values["fullName"] = PersonNameComponentsFormatter().string(from: name) }
        appleReply?(values, nil)
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        defer { appleReply = nil; authorization = nil }
        let cancelled = (error as? ASAuthorizationError)?.code == .canceled
        appleReply?(nil, cancelled ? "cancelled" : error.localizedDescription)
    }
}

extension SystemBridge: PHPickerViewControllerDelegate {
    private func selectPhoto(original: Bool, reply: @escaping WebReply) throws {
        guard photoReply == nil, presenter?.presentedViewController == nil else { throw BridgeError.busy }
        photoReply = reply
        useOriginal = original
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            let access = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            guard access == .authorized || access == .limited else {
                self.photoReply = nil
                reply(nil, String(localized: "photos.permission"))
                return
            }
            guard let presenter = self.presenter, presenter.presentedViewController == nil else {
                self.photoReply = nil
                reply(nil, BridgeError.busy.localizedDescription)
                return
            }
            var config = PHPickerConfiguration(photoLibrary: .shared())
            config.selectionLimit = 1
            config.filter = .images
            let picker = PHPickerViewController(configuration: config)
            picker.delegate = self
            presenter.present(picker, animated: true)
        }
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        let reply = photoReply
        photoReply = nil
        guard let provider = results.first?.itemProvider else {
            reply?(nil, "cancelled")
            return
        }
        let original = useOriginal
        provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, error in
            // 封面限制原图字节数，头像限制编码后的实际上传大小。
            let limit = 5 * 1024 * 1024
            guard let data, !original || data.count <= limit,
                  let jpeg = UIImage(data: data)?.jpegData(compressionQuality: 0.86),
                  original || jpeg.count <= limit else {
                DispatchQueue.main.async { reply?(nil, error?.localizedDescription ?? String(localized: "photos.size")) }
                return
            }
            let preview = "data:image/jpeg;base64," + jpeg.base64EncodedString()
            DispatchQueue.main.async { reply?(preview, nil) }
        }
    }
}
