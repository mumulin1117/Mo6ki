import Foundation
import RxSwift
import StoreKit

struct StoreKitPurchaseProof: Equatable {
    let orderID: UUID
    let productIdentifier: String
    let appleTransactionID: String
    let receiptData: String
}

protocol StoreKitPurchasing: AnyObject {
    func purchase(productIdentifier: String, orderID: UUID) -> Single<StoreKitPurchaseProof>
    func finish(appleTransactionID: String)
}

enum StoreKitPurchaseError: LocalizedError {
    case paymentsUnavailable
    case purchaseInProgress
    case productUnavailable
    case missingTransaction
    case missingReceipt
    case deferred

    var errorDescription: String? {
        switch self {
        case .paymentsUnavailable:
            return "Las compras no están disponibles en este dispositivo."
        case .purchaseInProgress:
            return "Hay otra compra en curso."
        case .productUnavailable:
            return "Este paquete de monedas no está disponible en App Store."
        case .missingTransaction:
            return "Apple no devolvió un número de transacción. Inténtalo de nuevo."
        case .missingReceipt:
            return "El recibo de App Store no está disponible. Inténtalo de nuevo."
        case .deferred:
            return "Esta compra está pendiente de aprobación."
        }
    }
}

final class StoreKitPurchaseService: NSObject, StoreKitPurchasing {
    private typealias PurchaseEvent = (SingleEvent<StoreKitPurchaseProof>) -> Void
    private struct RequestContext {
        let productIdentifier: String
        let orderID: UUID
        let event: PurchaseEvent
    }

    private let queue: SKPaymentQueue
    private let defaults: UserDefaults
    private var productRequests: [SKProductsRequest: RequestContext] = [:]
    private var activePurchase: RequestContext?
    private var transactions: [String: SKPaymentTransaction] = [:]

    init(
        queue: SKPaymentQueue = .default(),
        defaults: UserDefaults = .standard
    ) {
        self.queue = queue
        self.defaults = defaults
        super.init()
        queue.add(self)
    }

    func purchase(
        productIdentifier: String,
        orderID: UUID
    ) -> Single<StoreKitPurchaseProof> {
        Single.create { [weak self] event in
            guard let self else {
                event(.failure(StoreKitPurchaseError.productUnavailable))
                return Disposables.create()
            }
            guard SKPaymentQueue.canMakePayments() else {
                event(.failure(StoreKitPurchaseError.paymentsUnavailable))
                return Disposables.create()
            }
            guard self.activePurchase == nil, self.productRequests.isEmpty else {
                event(.failure(StoreKitPurchaseError.purchaseInProgress))
                return Disposables.create()
            }

            if let pendingTransaction = self.queue.transactions.first(where: {
                $0.payment.productIdentifier == productIdentifier
                    && $0.transactionState == .purchased
            }), let pendingOrderID = self.orderID(for: productIdentifier) {
                do {
                    event(.success(try self.makeProof(
                        transaction: pendingTransaction,
                        orderID: pendingOrderID
                    )))
                } catch {
                    event(.failure(error))
                }
                return Disposables.create()
            }

            let context = RequestContext(
                productIdentifier: productIdentifier,
                orderID: orderID,
                event: event
            )
            let request = SKProductsRequest(productIdentifiers: [productIdentifier])
            self.productRequests[request] = context
            request.delegate = self
            request.start()
            return Disposables.create()
        }
    }

    func finish(appleTransactionID: String) {
        guard let transaction = transactions.removeValue(forKey: appleTransactionID) else {
            return
        }
        queue.finishTransaction(transaction)
        defaults.removeObject(forKey: orderKey(productIdentifier: transaction.payment.productIdentifier))
    }

    private func orderKey(productIdentifier: String) -> String {
        "moki.storekit.order.\(productIdentifier)"
    }

    private func orderID(for productIdentifier: String) -> UUID? {
        defaults.string(forKey: orderKey(productIdentifier: productIdentifier)).flatMap(UUID.init)
    }

    private func makeProof(
        transaction: SKPaymentTransaction,
        orderID: UUID
    ) throws -> StoreKitPurchaseProof {
        guard let transactionID = transaction.transactionIdentifier else {
            throw StoreKitPurchaseError.missingTransaction
        }
        guard let receiptURL = Bundle.main.appStoreReceiptURL,
              let receipt = try? Data(contentsOf: receiptURL),
              !receipt.isEmpty
        else {
            throw StoreKitPurchaseError.missingReceipt
        }
        transactions[transactionID] = transaction
        return StoreKitPurchaseProof(
            orderID: orderID,
            productIdentifier: transaction.payment.productIdentifier,
            appleTransactionID: transactionID,
            receiptData: receipt.base64EncodedString()
        )
    }
}

extension StoreKitPurchaseService: SKProductsRequestDelegate, SKRequestDelegate {
    func productsRequest(_ request: SKProductsRequest, didReceive response: SKProductsResponse) {
        guard let context = productRequests.removeValue(forKey: request) else { return }
        guard let product = response.products.first(where: {
            $0.productIdentifier == context.productIdentifier
        }) else {
            context.event(.failure(StoreKitPurchaseError.productUnavailable))
            return
        }

        activePurchase = context
        defaults.set(
            context.orderID.uuidString.lowercased(),
            forKey: orderKey(productIdentifier: context.productIdentifier)
        )
        queue.add(SKPayment(product: product))
    }

    func request(_ request: SKRequest, didFailWithError error: Error) {
        guard let productRequest = request as? SKProductsRequest,
              let context = productRequests.removeValue(forKey: productRequest)
        else { return }
        context.event(.failure(error))
    }
}

extension StoreKitPurchaseService: SKPaymentTransactionObserver {
    func paymentQueue(
        _ queue: SKPaymentQueue,
        updatedTransactions transactionUpdates: [SKPaymentTransaction]
    ) {
        transactionUpdates.forEach { transaction in
            let productIdentifier = transaction.payment.productIdentifier
            switch transaction.transactionState {
            case .purchased:
                guard let context = activePurchase,
                      context.productIdentifier == productIdentifier,
                      let orderID = orderID(for: productIdentifier)
                else { return }
                activePurchase = nil
                do {
                    context.event(.success(try makeProof(
                        transaction: transaction,
                        orderID: orderID
                    )))
                } catch {
                    context.event(.failure(error))
                }
            case .failed:
                let context = activePurchase
                activePurchase = nil
                defaults.removeObject(forKey: orderKey(productIdentifier: productIdentifier))
                queue.finishTransaction(transaction)
                if let error = transaction.error as? SKError, error.code == .paymentCancelled {
                    context?.event(.failure(error))
                } else {
                    context?.event(.failure(transaction.error ?? StoreKitPurchaseError.productUnavailable))
                }
            case .deferred:
                activePurchase?.event(.failure(StoreKitPurchaseError.deferred))
                activePurchase = nil
            case .restored:
                queue.finishTransaction(transaction)
            case .purchasing:
                break
            @unknown default:
                break
            }
        }
    }
}
