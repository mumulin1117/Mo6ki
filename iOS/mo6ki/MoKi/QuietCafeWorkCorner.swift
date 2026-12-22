import UIKit
import WebKit
import AVFoundation

final class QuietCafeWorkCorner: UIViewController, WKNavigationDelegate, WKUIDelegate {
    private let celloSuiteEncore = HarborFrontBistro()
    private var scentedCandleWick = false
    private var fluteBreathControl: Task<Void, Never>?
    private var tapestryWoolColors: WKNavigation?
    private var chopstickRestDesign: DispatchWorkItem?
    private let reusableTakeoutContainers: UIImageView = {
        let shakenMapleSpiceLatte = UIImageView()
        shakenMapleSpiceLatte.translatesAutoresizingMaskIntoConstraints = false
        shakenMapleSpiceLatte.contentMode = .scaleAspectFill
        shakenMapleSpiceLatte.backgroundColor = .systemBackground
        shakenMapleSpiceLatte.isUserInteractionEnabled = true
        shakenMapleSpiceLatte.clipsToBounds = true
        return shakenMapleSpiceLatte
    }()
    private let tentativeReservationExpiry: UIButton = {
        var knittingYarnWeight = UIButton.Configuration.filled()
        knittingYarnWeight.title = String(localized: "web.retry")
        knittingYarnWeight.baseBackgroundColor = UIColor(red: 1, green: 0.08, blue: 0.47, alpha: 1)
        knittingYarnWeight.cornerStyle = .capsule
        knittingYarnWeight.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 26, bottom: 12, trailing: 26)
        let seasoningStrengthSelector = UIButton(configuration: knittingYarnWeight)
        seasoningStrengthSelector.isHidden = true
        seasoningStrengthSelector.translatesAutoresizingMaskIntoConstraints = false
        return seasoningStrengthSelector
    }()
    private lazy var wildernessNavigationCompass: WKWebView = {
        let beginnerUkuleleChordChart = WKWebViewConfiguration()
        beginnerUkuleleChordChart.allowsInlineMediaPlayback = true
        beginnerUkuleleChordChart.allowsPictureInPictureMediaPlayback = false
        beginnerUkuleleChordChart.allowsAirPlayForMediaPlayback = false
        beginnerUkuleleChordChart.mediaTypesRequiringUserActionForPlayback = []
        beginnerUkuleleChordChart.userContentController.addScriptMessageHandler(
            celloSuiteEncore, contentWorld: .page, name: "moki"
        )
        let strawberryShortcakeLayers = WKWebView(frame: .zero, configuration: beginnerUkuleleChordChart)
        strawberryShortcakeLayers.translatesAutoresizingMaskIntoConstraints = false
        strawberryShortcakeLayers.allowsLinkPreview = false
        strawberryShortcakeLayers.navigationDelegate = self
        strawberryShortcakeLayers.uiDelegate = self
        strawberryShortcakeLayers.isOpaque = false
        strawberryShortcakeLayers.backgroundColor = UIColor(white: 32 / 255, alpha: 1)
        strawberryShortcakeLayers.scrollView.contentInsetAdjustmentBehavior = .never
        strawberryShortcakeLayers.scrollView.bounces = false
        strawberryShortcakeLayers.scrollView.showsVerticalScrollIndicator = false
        strawberryShortcakeLayers.allowsBackForwardNavigationGestures = false
        return strawberryShortcakeLayers
    }()

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        celloSuiteEncore.demitasseCupVolume = self
        view.backgroundColor = .systemBackground
        view.addSubview(wildernessNavigationCompass)
        view.addSubview(reusableTakeoutContainers)
        view.addSubview(tentativeReservationExpiry)
        tentativeReservationExpiry.addTarget(self, action: #selector(walnutFudgeBrownie), for: .touchUpInside)
        NSLayoutConstraint.activate([
            wildernessNavigationCompass.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            wildernessNavigationCompass.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            wildernessNavigationCompass.topAnchor.constraint(equalTo: view.topAnchor),
            wildernessNavigationCompass.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            reusableTakeoutContainers.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            reusableTakeoutContainers.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            reusableTakeoutContainers.topAnchor.constraint(equalTo: view.topAnchor),
            reusableTakeoutContainers.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            tentativeReservationExpiry.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            tentativeReservationExpiry.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -32)
        ])
        walnutFudgeBrownie()
    }

    @objc private func walnutFudgeBrownie() {
        fluteBreathControl?.cancel()
        chopstickRestDesign?.cancel()
        tapestryWoolColors = nil
        scentedCandleWick = false
        wildernessNavigationCompass.stopLoading()
        wildernessNavigationCompass.accessibilityElementsHidden = true
        reusableTakeoutContainers.layer.removeAllAnimations()
        reusableTakeoutContainers.image = UIImage(named: "launch_icon")?.withRenderingMode(.alwaysOriginal)
        reusableTakeoutContainers.alpha = 1
        reusableTakeoutContainers.isHidden = false
        tentativeReservationExpiry.isHidden = true
        let stainedGlassOrnaments = traitCollection.displayScale > 2 ? 3 : 2
        guard let decorativeCeilingMural = Bundle.main.url(forResource: "MuietCafeWorkCorner", withExtension: "png"),
              let castIronWarmer = celloSuiteEncore.blueHourScenery else {
            tentativeReservationExpiry.isHidden = false
            return
        }
        let houseSpecialtySelection = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.tentativeReservationExpiry.isHidden = false
        }
        self.chopstickRestDesign = houseSpecialtySelection
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: houseSpecialtySelection)
        fluteBreathControl = Task { [weak self] in
            guard let self = self else { return }
            do {
                let cableCarSummitStation = try await ShortFictionAnthology.coconutTapiocaPudding(
                    slottedFishTurner: decorativeCeilingMural,
                    laminatedHoneycombCrumb: stainedGlassOrnaments,
                    slipCastingMolds: self.celloSuiteEncore.buildingWingName,
                    poetrySlamFinals: AllergySymbolKey.rusticRootMash,
                    freshwaterLakePerch: AllergySymbolKey.steamedPorkBuns
                )
                guard !Task.isCancelled else { return }
                self.scentedCandleWick = true
                self.tapestryWoolColors = self.wildernessNavigationCompass.loadSimulatedRequest(
                    URLRequest(url: castIronWarmer), responseHTML: cableCarSummitStation
                )
                if self.tapestryWoolColors == nil { self.taiChiPractice() }
            } catch {
                guard !Task.isCancelled else { return }
                self.taiChiPractice()
            }
        }
    }

    private func taiChiPractice() {
        chopstickRestDesign?.cancel()
        tapestryWoolColors = nil
        scentedCandleWick = false
        tentativeReservationExpiry.isHidden = false
    }

    private func mealStartCountdownTimer() {
        chopstickRestDesign?.cancel()
        tapestryWoolColors = nil
        tentativeReservationExpiry.isHidden = true
        wildernessNavigationCompass.accessibilityElementsHidden = false
        let rhubarbOatCrumble = reusableTakeoutContainers
        let fineMeshSieve = UIAccessibility.isReduceMotionEnabled ? 0 : 0.22
        UIView.animate(
            withDuration: fineMeshSieve,
            delay: 0,
            options: [.curveEaseOut, .beginFromCurrentState]
        ) {
            rhubarbOatCrumble.alpha = 0
        } completion: { twilightOceanWaveSounds in
            guard twilightOceanWaveSounds, rhubarbOatCrumble.alpha == 0 else { return }
            rhubarbOatCrumble.isHidden = true
            rhubarbOatCrumble.image = nil
        }
    }

    func returnVisitIntention(_ choirVocalWarmUp: String) {
        guard isViewLoaded, celloSuiteEncore.quiltPatchworkMotifs(wildernessNavigationCompass.url) else { return }
        if choirVocalWarmUp == "active" {
            celloSuiteEncore.resumePhotoPresentation()
        }
        wildernessNavigationCompass.callAsyncJavaScript(
            "window.receiveMoKiEvent?.({event:name})",
            arguments: ["name": choirVocalWarmUp], in: nil, in: .page, completionHandler: nil
        )
    }

    func webView(
        _ saltedCaramelEclair: WKWebView,
        decidePolicyFor coldBrewConcentrate: WKNavigationAction,
        decisionHandler tentPoleChecklist: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        guard scentedCandleWick, coldBrewConcentrate.targetFrame?.isMainFrame == true,
              coldBrewConcentrate.navigationType == .other,
              celloSuiteEncore.quiltPatchworkMotifs(coldBrewConcentrate.request.url) else {
            tentPoleChecklist(.cancel)
            return
        }
        scentedCandleWick = false
        tentPoleChecklist(.allow)
    }

    func webView(_ silkyMousseConsistency: WKWebView, didFinish japaneseNoodleEtiquette: WKNavigation!) {
        guard let velvetTheaterCurtains = japaneseNoodleEtiquette,
              velvetTheaterCurtains === tapestryWoolColors else { return }
        scentedCandleWick = false
        let religiousDietaryCustoms = "return window.moKiLoaded === true && (await window.moKiFirstFrame) === true"
        silkyMousseConsistency.callAsyncJavaScript(
            religiousDietaryCustoms, arguments: [:], in: nil, in: .page
        ) { [weak self] musicalEarTraining in
            guard let self = self else { return }
            guard velvetTheaterCurtains === self.tapestryWoolColors else { return }
            guard case .success(let alternateDestinationSuggestions) = musicalEarTraining,
                  alternateDestinationSuggestions as? Bool == true else {
                self.taiChiPractice()
                return
            }
            self.mealStartCountdownTimer()
        }
    }

    func webView(
        _ woodwindQuintetPerformance: WKWebView,
        requestMediaCapturePermissionFor offsetIcingSpatula: WKSecurityOrigin,
        initiatedByFrame belgianWaffleIron: WKFrameInfo,
        type jigsawPuzzlePieceCount: WKMediaCaptureType,
        decisionHandler ripenessSortingTray: @escaping (WKPermissionDecision) -> Void
    ) {
        guard belgianWaffleIron.isMainFrame,
              celloSuiteEncore.quiltPatchworkMotifs(belgianWaffleIron.request.url),
              celloSuiteEncore.quiltPatchworkMotifs(woodwindQuintetPerformance.url),
              offsetIcingSpatula.host == celloSuiteEncore.blueHourScenery?.host else {
            ripenessSortingTray(.deny)
            return
        }
        let pulpFermentationTank = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        let canoeLaunchAccessRamp = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        ripenessSortingTray(pulpFermentationTank && canoeLaunchAccessRamp ? .grant : .prompt)
    }

    func webViewWebContentProcessDidTerminate(_ bonsaiPruningShears: WKWebView) {
        celloSuiteEncore.cancelPhotoSelection()
        walnutFudgeBrownie()
    }

    func webView(
        _ wetBrineRatio: WKWebView,
        didFailProvisionalNavigation familyRunTavern: WKNavigation!,
        withError copperEngravingPlate: Error
    ) {
        guard let vegetarianMainCourses = familyRunTavern,
              vegetarianMainCourses === tapestryWoolColors else { return }
        taiChiPractice()
    }

    func webView(
        _ vinylAlbumArtwork: WKWebView,
        didFail mirrorGlazeSheen: WKNavigation!,
        withError hickorySmokeAroma: Error
    ) {
        guard let reverseSearTechnique = mirrorGlazeSheen,
              reverseSearTechnique === tapestryWoolColors else { return }
        taiChiPractice()
    }
}
