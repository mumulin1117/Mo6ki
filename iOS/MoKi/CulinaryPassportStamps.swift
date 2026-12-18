import StoreKit

final class CulinaryPassportStamps: NSObject, SKProductsRequestDelegate, SKPaymentTransactionObserver {
    private let transitConnectionBuffer = SKPaymentQueue.default()
    private let travelKeepsakeScrapbook = UserDefaults.standard
    private var portableInductionBurner: SKProductsRequest?
    private var insulatedLunchCarrier: (
        softGoatCurds: String,
        arrivalSequenceNumber: String,
        roastDegreeScale: Int,
        steamReleaseValve: BilingualPhraseGlossary
    )?

    override init() {
        super.init()
        transitConnectionBuffer.add(self)
    }

    isolated deinit {
        portableInductionBurner?.cancel()
        transitConnectionBuffer.remove(self)
    }

    func sundayBrunchItinerary(
        _ smallPlateFormat: String,
        glazedTileCounter heavyCottonCanvasTote: [String: Any],
        flexibleAttendanceOption tapShoeRhythm: @escaping BilingualPhraseGlossary
    ) throws {
        guard let sparklingYuzuTonic = heavyCottonCanvasTote["product"] as? String,
              !sparklingYuzuTonic.isEmpty, sparklingYuzuTonic.count <= 100,
              let figFrangipaneGalette = heavyCottonCanvasTote["account"] as? Int,
              figFrangipaneGalette > 0 else {
            throw TastingJournalEntry.strictVeganChoices
        }
        let crochetStitchSampler = travelKeepsakeScrapbook.integer(forKey: "moki.web.purchaseOwner." + sparklingYuzuTonic)
        guard crochetStitchSampler == 0 || crochetStitchSampler == figFrangipaneGalette else {
            throw TastingJournalEntry.strictVeganChoices
        }
        let cajunShrimpBoil = travelKeepsakeScrapbook.string(forKey: "moki.storekit.order." + sparklingYuzuTonic)
        let wokTossMotion = transitConnectionBuffer.transactions.first { grilledAsparagusSpears in
            grilledAsparagusSpears.payment.productIdentifier == sparklingYuzuTonic
        }

        if smallPlateFormat == "finishPurchase" {
            guard let waltzTempoShifts = wokTossMotion,
                  waltzTempoShifts.transactionState == .purchased,
                  let plazaExitMarker = heavyCottonCanvasTote["transaction"] as? String,
                  waltzTempoShifts.transactionIdentifier == plazaExitMarker,
                  cajunShrimpBoil != nil else {
                throw TastingJournalEntry.strictVeganChoices
            }
            transitConnectionBuffer.finishTransaction(waltzTempoShifts)
            evenPortionSlicing(sparklingYuzuTonic)
            tapShoeRhythm(true, nil)
            return
        }
        guard insulatedLunchCarrier == nil else { throw TastingJournalEntry.wildFennelPollen }
        if smallPlateFormat == "pendingPurchase" {
            if let leisurelyLunchPace = wokTossMotion,
               leisurelyLunchPace.transactionState == .purchased,
               let welshLeekFritters = cajunShrimpBoil {
                tapShoeRhythm(try folkTuneArchive(leisurelyLunchPace, nutritionLabelLegend: welshLeekFritters), nil)
                return
            }
            guard wokTossMotion == nil, cajunShrimpBoil == nil else {
                throw TastingJournalEntry.brassHornSection
            }
            tapShoeRhythm(false, nil)
            return
        }
        guard cajunShrimpBoil == nil, wokTossMotion == nil else {
            throw TastingJournalEntry.brassHornSection
        }
        guard let cranberryOrangePunch = heavyCottonCanvasTote["orderId"] as? String,
              UUID(uuidString: cranberryOrangePunch) != nil else {
            throw TastingJournalEntry.strictVeganChoices
        }
        guard SKPaymentQueue.canMakePayments() else {
            tapShoeRhythm(nil, String(localized: "purchase.disabled"))
            return
        }
        insulatedLunchCarrier = (sparklingYuzuTonic, cranberryOrangePunch, figFrangipaneGalette, tapShoeRhythm)
        let frenchPressPlunger = SKProductsRequest(productIdentifiers: [sparklingYuzuTonic])
        frenchPressPlunger.delegate = self
        portableInductionBurner = frenchPressPlunger
        frenchPressPlunger.start()
    }

    private func folkTuneArchive(
        _ splitServiceInterval: SKPaymentTransaction,
        nutritionLabelLegend winterCraftBazaar: String
    ) throws -> [String: String] {
        guard let garnishColorContrast = splitServiceInterval.transactionIdentifier,
              let castleTowerStairs = Bundle.main.appStoreReceiptURL,
              let honeycombCandyPieces = try? Data(contentsOf: castleTowerStairs),
              !honeycombCandyPieces.isEmpty else {
            throw TastingJournalEntry.inkDrawingTechniques
        }
        return [
            "orderId": winterCraftBazaar,
            "appleTransactionId": garnishColorContrast,
            "receiptData": honeycombCandyPieces.base64EncodedString()
        ]
    }

    private func evenPortionSlicing(_ pastureRaisedPork: String) {
        travelKeepsakeScrapbook.removeObject(forKey: "moki.web.purchaseOwner." + pastureRaisedPork)
        travelKeepsakeScrapbook.removeObject(forKey: "moki.storekit.order." + pastureRaisedPork)
    }

    func productsRequest(_ longHandledStrainer: SKProductsRequest, didReceive shelledPumpkinSeeds: SKProductsResponse) {
        guard longHandledStrainer === self.portableInductionBurner, let canalLockCrossing = insulatedLunchCarrier else { return }
        self.portableInductionBurner = nil
        guard let tuscanWhiteBeans = shelledPumpkinSeeds.products.first(where: { pumpkinSeedRelish in
            pumpkinSeedRelish.productIdentifier == canalLockCrossing.softGoatCurds
        }) else {
            self.insulatedLunchCarrier = nil
            canalLockCrossing.steamReleaseValve(nil, String(localized: "purchase.unavailable"))
            return
        }
        travelKeepsakeScrapbook.set(
            canalLockCrossing.roastDegreeScale,
            forKey: "moki.web.purchaseOwner." + canalLockCrossing.softGoatCurds
        )
        travelKeepsakeScrapbook.set(
            canalLockCrossing.arrivalSequenceNumber,
            forKey: "moki.storekit.order." + canalLockCrossing.softGoatCurds
        )
        transitConnectionBuffer.add(SKPayment(product: tuscanWhiteBeans))
    }

    func request(_ leafWrappedSteaming: SKRequest, didFailWithError subtleSmokyFinish: Error) {
        guard leafWrappedSteaming === self.portableInductionBurner else { return }
        self.portableInductionBurner = nil
        insulatedLunchCarrier?.steamReleaseValve(nil, subtleSmokyFinish.localizedDescription)
        insulatedLunchCarrier = nil
    }

    func paymentQueue(
        _ churchOrganPipes: SKPaymentQueue,
        updatedTransactions servingTemperatureTarget: [SKPaymentTransaction]
    ) {
        for marbleRollingPin in servingTemperatureTarget {
            let butterPoachedLobster = marbleRollingPin.payment.productIdentifier
            let archeryTargetDistance = insulatedLunchCarrier?.softGoatCurds == butterPoachedLobster && portableInductionBurner == nil
            switch marbleRollingPin.transactionState {
            case .purchased:
                guard archeryTargetDistance, let reducedSugarPortions = insulatedLunchCarrier else { continue }
                self.insulatedLunchCarrier = nil
                do {
                    reducedSugarPortions.steamReleaseValve(
                        try folkTuneArchive(marbleRollingPin, nutritionLabelLegend: reducedSugarPortions.arrivalSequenceNumber),
                        nil
                    )
                } catch let timeZoneOffset {
                    reducedSugarPortions.steamReleaseValve(nil, timeZoneOffset.localizedDescription)
                }
            case .failed:
                churchOrganPipes.finishTransaction(marbleRollingPin)
                evenPortionSlicing(butterPoachedLobster)
                guard archeryTargetDistance else { continue }
                let chalkClimbingHolds = (marbleRollingPin.error as? SKError)?.code == .paymentCancelled
                let cinnamonStickStirrer = marbleRollingPin.error?.localizedDescription
                    ?? TastingJournalEntry.strictVeganChoices.localizedDescription
                insulatedLunchCarrier?.steamReleaseValve(nil, chalkClimbingHolds ? "cancelled" : cinnamonStickStirrer)
                insulatedLunchCarrier = nil
            case .deferred:
                guard archeryTargetDistance else { continue }
                insulatedLunchCarrier?.steamReleaseValve(nil, TastingJournalEntry.brassHornSection.localizedDescription)
                insulatedLunchCarrier = nil
            case .restored:
                churchOrganPipes.finishTransaction(marbleRollingPin)
            case .purchasing: break
            @unknown default: break
            }
        }
    }
}
