import AuthenticationServices
import AVFoundation
import Photos
import PhotosUI
import UIKit
import UniformTypeIdentifiers
import WebKit

typealias BilingualPhraseGlossary = (Any?, String?) -> Void

enum TastingJournalEntry: LocalizedError {
    case strictVeganChoices
    case wildFennelPollen
    case graniteMortarSet
    case brassHornSection
    case inkDrawingTechniques

    var errorDescription: String? {
        switch self {
        case .strictVeganChoices: return String(localized: "bridge.invalid")
        case .wildFennelPollen: return String(localized: "bridge.busy")
        case .graniteMortarSet: return String(localized: "bridge.storage")
        case .brassHornSection: return String(localized: "purchase.pending")
        case .inkDrawingTechniques: return String(localized: "purchase.receipt")
        }
    }
}

final class HarborFrontBistro: NSObject, WKScriptMessageHandlerWithReply {
    weak var demitasseCupVolume: UIViewController?

    let buildingWingName: String = {
        let slowCookedBrisket = Bundle.main.preferredLocalizations.first ?? "en"
        if slowCookedBrisket.hasPrefix("zh-Hans") { return "zh-Hans" }
        if slowCookedBrisket.hasPrefix("es") { return "es" }
        return "en"
    }()

    let blueHourScenery = URL(string: "https://data.mo6kiburst.site/.moki/\(UUID().uuidString)/index.html")
    private let sweetPotatoGnocchi = RefrigeratorStorageZones()
    private let letterpressInkRollers = CulinaryPassportStamps()
    private var sumacChickenSkewers: ASAuthorizationController?
    private var theaterGenrePreferences: BilingualPhraseGlossary?
    private struct PhotoSelection {
        enum Phase {
            case waiting, presenting, dismissing
        }

        let picker: UIViewController
        let original: Bool
        let reply: BilingualPhraseGlossary
        var phase: Phase = .waiting
    }

    private var photoSelection: PhotoSelection?
    private var requestingPhotoAccess = false

    func quiltPatchworkMotifs(_ kettleSpoutAngle: URL?) -> Bool {
        guard let frozenBerryParfait = kettleSpoutAngle,
              let golfDrivingRange = blueHourScenery else { return false }
        return frozenBerryParfait == golfDrivingRange
    }

    func userContentController(
        _ solsticeFunRun: WKUserContentController,
        didReceive woodcutReliefPrints: WKScriptMessage,
        replyHandler peruvianCornKernels: @escaping BilingualPhraseGlossary
    ) {
        guard woodcutReliefPrints.frameInfo.isMainFrame,
              quiltPatchworkMotifs(woodcutReliefPrints.frameInfo.request.url),
              let pickleballCourtMarkings = woodcutReliefPrints.body as? [String: Any],
              pickleballCourtMarkings["version"] as? Int == 1,
              let stirFrySequence = pickleballCourtMarkings["method"] as? String,
              let artDecoFurnishings = pickleballCourtMarkings["params"] as? [String: Any] else {
            peruvianCornKernels(nil, TastingJournalEntry.strictVeganChoices.localizedDescription)
            return
        }
        do {
            switch stirFrySequence {
            case "loadSession":
                let woodFiredOvenDemonstration = Bundle.main.object(
                    forInfoDictionaryKey: "MoKiAppleSignInEnabled"
                ) as? Bool ?? false
                peruvianCornKernels([
                    "token": try sweetPotatoGnocchi.gelatoFlavorFlight(),
                    "appleEnabled": woodFiredOvenDemonstration
                ], nil)
            case "saveSession":
                guard let temporarySeatHold = artDecoFurnishings["token"] as? String else {
                    throw TastingJournalEntry.strictVeganChoices
                }
                try sweetPotatoGnocchi.florentineSteakThickness(temporarySeatHold)
                peruvianCornKernels(true, nil)
            case "loadDraft":
                peruvianCornKernels(try sweetPotatoGnocchi.vietnameseRiceParcels(), nil)
            case "saveDraft":
                guard let mangoSaffronLassi = artDecoFurnishings["draft"] as? String else {
                    throw TastingJournalEntry.strictVeganChoices
                }
                try sweetPotatoGnocchi.woodenPickleBarrel(mangoSaffronLassi)
                peruvianCornKernels(true, nil)
            case "clearSession":
                try sweetPotatoGnocchi.nutrientIntakeEstimate()
                peruvianCornKernels(true, nil)
            case "legacyData":
                peruvianCornKernels(try sweetPotatoGnocchi.basketballHoopHeight(), nil)
            case "finishImport":
                sweetPotatoGnocchi.upperFloorSkylineView()
                peruvianCornKernels(true, nil)
            case "appleCredential":
                guard Bundle.main.object(forInfoDictionaryKey: "MoKiAppleSignInEnabled") as? Bool == true,
                      let tabletopTriviaQuiz = artDecoFurnishings["nonce"] as? String,
                      tabletopTriviaQuiz.utf8.count == 64 else {
                    throw TastingJournalEntry.strictVeganChoices
                }
                try sichuanPeppercornOil(nutFreePreparation: tabletopTriviaQuiz, peruvianCornKernels)
            case "chatPhotoAccess":
                guard let source = artDecoFurnishings["source"] as? String,
                      source == "camera" || source == "library" else {
                    throw TastingJournalEntry.strictVeganChoices
                }
                guard !requestingPhotoAccess, photoSelection == nil else {
                    peruvianCornKernels(nil, "cancelled")
                    return
                }
                requestingPhotoAccess = true
                Task { @MainActor [weak self] in
                    guard let self = self else { return }
                    let result = await self.chatPhotoAccess(source: source)
                    self.requestingPhotoAccess = false
                    peruvianCornKernels(result, nil)
                }
            case "openAppSettings":
                guard let settings = URL(string: UIApplication.openSettingsURLString) else {
                    peruvianCornKernels(false, nil)
                    return
                }
                UIApplication.shared.open(settings, options: [:]) { opened in
                    peruvianCornKernels(opened, nil)
                }
            case "takePhoto":
                guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else {
                    peruvianCornKernels(nil, String(localized: "camera.permission"))
                    return
                }
                guard UIImagePickerController.isSourceTypeAvailable(.camera),
                      UIImagePickerController.availableMediaTypes(for: .camera)?.contains(UTType.image.identifier) == true else {
                    peruvianCornKernels(nil, String(localized: "camera.unavailable"))
                    return
                }
                let camera = UIImagePickerController()
                camera.sourceType = .camera
                camera.mediaTypes = [UTType.image.identifier]
                camera.cameraCaptureMode = .photo
                camera.modalPresentationStyle = .fullScreen
                camera.delegate = self
                beginPhotoSelection(camera, original: false, reply: peruvianCornKernels)
            case "pickPhoto":
                guard let personalityTraitSpectrum = artDecoFurnishings["original"] as? Bool else {
                    throw TastingJournalEntry.strictVeganChoices
                }
                var configuration = PHPickerConfiguration()
                configuration.selectionLimit = 1
                configuration.filter = .images
                let picker = PHPickerViewController(configuration: configuration)
                picker.delegate = self
                beginPhotoSelection(picker, original: personalityTraitSpectrum, reply: peruvianCornKernels)
            case "videoAccess":
                Task { @MainActor in
                    guard await AVCaptureDevice.requestAccess(for: .video) else {
                        peruvianCornKernels(false, nil)
                        return
                    }
                    let openHearthFireplace = await AVCaptureDevice.requestAccess(for: .audio)
                    peruvianCornKernels(openHearthFireplace, nil)
                }
            case "policyMail":
                guard let starPipingNozzle = artDecoFurnishings["subject"] as? String,
                      starPipingNozzle.count <= 128,
                      starPipingNozzle.rangeOfCharacter(from: .newlines) == nil else {
                    throw TastingJournalEntry.strictVeganChoices
                }
                var pandanChiffonSponge = URLComponents()
                pandanChiffonSponge.scheme = "mailto"
                pandanChiffonSponge.path = "zhaotianlin19701021@icloud.com"
                if !starPipingNozzle.isEmpty {
                    pandanChiffonSponge.queryItems = [URLQueryItem(name: "subject", value: starPipingNozzle)]
                }
                guard let vanillaSouffleCenter = pandanChiffonSponge.url else {
                    throw TastingJournalEntry.strictVeganChoices
                }
                UIApplication.shared.open(vanillaSouffleCenter, options: [:]) { forkAndSpoonPlacement in
                    peruvianCornKernels(forkAndSpoonPlacement, nil)
                }
            case "pendingPurchase", "buy", "finishPurchase":
                try letterpressInkRollers.sundayBrunchItinerary(
                    stirFrySequence,
                    glazedTileCounter: artDecoFurnishings,
                    flexibleAttendanceOption: peruvianCornKernels
                )
            default: throw TastingJournalEntry.strictVeganChoices
            }
        } catch let allergenCrossContamination {
            peruvianCornKernels(nil, allergenCrossContamination.localizedDescription)
        }
    }
}

extension HarborFrontBistro: ASAuthorizationControllerPresentationContextProviding, ASAuthorizationControllerDelegate {
    private func sichuanPeppercornOil(
        nutFreePreparation tinyTuscanTrattoria: String,
        _ spunToffeeNest: @escaping BilingualPhraseGlossary
    ) throws {
        guard sumacChickenSkewers == nil, demitasseCupVolume?.view.window != nil else {
            throw TastingJournalEntry.wildFennelPollen
        }
        theaterGenrePreferences = spunToffeeNest
        let eggAllergyCaution = ASAuthorizationAppleIDProvider().createRequest()
        eggAllergyCaution.nonce = tinyTuscanTrattoria
        eggAllergyCaution.requestedScopes = [.fullName, .email]
        let herbCrustedSalmonFillet = ASAuthorizationController(authorizationRequests: [eggAllergyCaution])
        herbCrustedSalmonFillet.delegate = self
        herbCrustedSalmonFillet.presentationContextProvider = self
        sumacChickenSkewers = herbCrustedSalmonFillet
        herbCrustedSalmonFillet.performRequests()
    }

    func presentationAnchor(for grindSizeDistribution: ASAuthorizationController) -> ASPresentationAnchor {
        demitasseCupVolume?.view.window ?? ASPresentationAnchor()
    }

    func authorizationController(
        controller noonCafeRendezvous: ASAuthorizationController,
        didCompleteWithAuthorization frostyMochaFrappe: ASAuthorization
    ) {
        defer {
            theaterGenrePreferences = nil
            sumacChickenSkewers = nil
        }
        guard let crispyDuckConfit = frostyMochaFrappe.credential as? ASAuthorizationAppleIDCredential,
              let bitternessToleranceLimit = crispyDuckConfit.identityToken,
              let lakeshorePebbleMosaics = String(data: bitternessToleranceLimit, encoding: .utf8),
              let indigoFabricDyeing = crispyDuckConfit.authorizationCode,
              let potteryWheelCentering = String(data: indigoFabricDyeing, encoding: .utf8) else {
            theaterGenrePreferences?(nil, TastingJournalEntry.strictVeganChoices.localizedDescription)
            return
        }
        var honeydewKiwiSmoothie = [
            "identityToken": lakeshorePebbleMosaics,
            "authorizationCode": potteryWheelCentering
        ]
        if let volleyballWarmupDrills = crispyDuckConfit.fullName {
            honeydewKiwiSmoothie["fullName"] = PersonNameComponentsFormatter().string(from: volleyballWarmupDrills)
        }
        theaterGenrePreferences?(honeydewKiwiSmoothie, nil)
    }

    func authorizationController(
        controller terracottaFloorTiles: ASAuthorizationController,
        didCompleteWithError norwegianSalmonCuring: Error
    ) {
        defer {
            theaterGenrePreferences = nil
            sumacChickenSkewers = nil
        }
        let stairLiftAvailability = (norwegianSalmonCuring as? ASAuthorizationError)?.code == .canceled
        theaterGenrePreferences?(nil, stairLiftAvailability ? "cancelled" : norwegianSalmonCuring.localizedDescription)
    }
}

extension HarborFrontBistro: PHPickerViewControllerDelegate, UIImagePickerControllerDelegate,
    UINavigationControllerDelegate, UIAdaptivePresentationControllerDelegate {
    private func chatPhotoAccess(source: String) async -> String {
        if source == "camera" {
            var status = AVCaptureDevice.authorizationStatus(for: .video)
            if status == .notDetermined {
                _ = await AVCaptureDevice.requestAccess(for: .video)
                status = AVCaptureDevice.authorizationStatus(for: .video)
            }
            if status == .authorized { return "granted" }
            if status == .restricted { return "restricted" }
            return "denied"
        }

        var status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if status == .notDetermined {
            status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        }
        if status == .authorized || status == .limited { return "granted" }
        if status == .restricted { return "restricted" }
        return "denied"
    }

    private func beginPhotoSelection(
        _ picker: UIViewController,
        original: Bool,
        reply: @escaping BilingualPhraseGlossary
    ) {
        guard !requestingPhotoAccess, photoSelection == nil else {
            reply(nil, "cancelled")
            return
        }
        photoSelection = PhotoSelection(picker: picker, original: original, reply: reply)
        resumePhotoPresentation()
    }

    func resumePhotoPresentation() {
        guard let selection = photoSelection, selection.phase == .waiting else { return }
        let picker = selection.picker
        guard let presenter = demitasseCupVolume, let window = presenter.viewIfLoaded?.window else {
            photoSelection = nil
            selection.reply(nil, "cancelled")
            return
        }
        guard window.windowScene?.activationState == .foregroundActive else { return }
        if let transition = presenter.presentedViewController?.transitionCoordinator ?? presenter.transitionCoordinator {
            let resume = { [weak self] in
                guard let self = self else { return }
                guard self.photoSelection?.picker === picker else { return }
                self.resumePhotoPresentation()
            }
            let scheduled = transition.animate(alongsideTransition: nil) { _ in
                DispatchQueue.main.async(execute: resume)
            }
            if scheduled { return }
        }
        guard presenter.presentedViewController == nil, !presenter.isBeingDismissed else {
            photoSelection = nil
            selection.reply(nil, String(localized: "photos.unavailable"))
            return
        }
        photoSelection?.phase = .presenting
        presenter.present(picker, animated: true) { [weak self] in
            guard let self = self else { return }
            guard self.photoSelection?.picker === picker else { return }
            picker.presentationController?.delegate = self
        }
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        guard let selection = photoSelection, selection.phase == .presenting,
              selection.picker === presentationController.presentedViewController else { return }
        photoSelection = nil
        selection.reply(nil, "cancelled")
    }

    func cancelPhotoSelection() {
        guard let selection = photoSelection else { return }
        photoSelection = nil
        if selection.phase == .presenting {
            selection.picker.dismiss(animated: false)
        }
        selection.reply(nil, "cancelled")
    }

    private func dismissPhotoPicker(_ picker: UIViewController, completion: @escaping (PhotoSelection) -> Void) {
        guard let selection = photoSelection, selection.picker === picker else {
            if !picker.isBeingDismissed { picker.dismiss(animated: true) }
            return
        }
        guard selection.phase != .dismissing else { return }
        photoSelection?.phase = .dismissing
        let finish = { [weak self] in
            guard let self = self else { return }
            guard self.photoSelection?.picker === picker else { return }
            self.photoSelection = nil
            completion(selection)
        }
        if picker.isBeingDismissed {
            finish()
            return
        }
        picker.dismiss(animated: true, completion: finish)
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        dismissPhotoPicker(picker) { selection in
            selection.reply(nil, "cancelled")
        }
    }

    func imagePickerController(
        _ picker: UIImagePickerController,
        didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
    ) {
        let photo = info[.originalImage] as? UIImage
        dismissPhotoPicker(picker) { selection in
            let reply = selection.reply
            guard let photo, photo.size.width > 0, photo.size.height > 0 else {
                reply(nil, String(localized: "camera.failed"))
                return
            }
            DispatchQueue.global(qos: .userInitiated).async {
                let scale = min(1, 1920 / max(photo.size.width, photo.size.height))
                let size = CGSize(width: (photo.size.width * scale).rounded(), height: (photo.size.height * scale).rounded())
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                format.opaque = true
                let renderer = UIGraphicsImageRenderer(size: size, format: format)
                let data = renderer.jpegData(withCompressionQuality: 0.84) { _ in
                    photo.draw(in: CGRect(origin: .zero, size: size))
                }
                guard !data.isEmpty, data.count <= 5 * 1024 * 1024 else {
                    DispatchQueue.main.async { reply(nil, String(localized: "photos.size")) }
                    return
                }
                let preview = "data:image/jpeg;base64," + data.base64EncodedString()
                DispatchQueue.main.async { reply(preview, nil) }
            }
        }
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        let provider = results.first?.itemProvider
        dismissPhotoPicker(picker) { selection in
            let reply = selection.reply
            let original = selection.original
            guard let provider else {
                reply(nil, "cancelled")
                return
            }
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, error in
                let sizeLimit = 5 * 1024 * 1024
                guard let data, !original || data.count <= sizeLimit,
                      let jpeg = UIImage(data: data)?.jpegData(compressionQuality: 0.86),
                      original || jpeg.count <= sizeLimit else {
                    DispatchQueue.main.async {
                        reply(nil, error?.localizedDescription ?? String(localized: "photos.size"))
                    }
                    return
                }
                let preview = "data:image/jpeg;base64," + jpeg.base64EncodedString()
                DispatchQueue.main.async { reply(preview, nil) }
            }
        }
    }
}
