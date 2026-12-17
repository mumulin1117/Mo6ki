import StoreKit

// 仅管理 StoreKit 1 队列及凭证。订单创建、服务端验单和余额都由 H5 处理。
final class StoreKitService: NSObject, SKProductsRequestDelegate, SKPaymentTransactionObserver {
    private let queue = SKPaymentQueue.default()
    private let defaults = UserDefaults.standard
    private var request: SKProductsRequest?
    private var active: (product: String, order: String, account: Int, reply: WebReply)?

    override init() {
        super.init()
        queue.add(self)
    }

    isolated deinit {
        request?.cancel()
        queue.remove(self)
    }

    func handle(_ method: String, params: [String: Any], reply: @escaping WebReply) throws {
        guard let product = params["product"] as? String, !product.isEmpty, product.count <= 100,
              let account = params["account"] as? Int, account > 0 else { throw BridgeError.invalid }
        let owner = defaults.integer(forKey: "moki.web.purchaseOwner." + product)
        guard owner == 0 || owner == account else { throw BridgeError.invalid }
        let order = defaults.string(forKey: "moki.storekit.order." + product)
        let transaction = queue.transactions.first { $0.payment.productIdentifier == product }

        if method == "finishPurchase" {
            guard let transaction, transaction.transactionState == .purchased,
                  let identifier = params["transaction"] as? String,
                  transaction.transactionIdentifier == identifier, order != nil else { throw BridgeError.invalid }
            queue.finishTransaction(transaction)
            forget(product)
            reply(true, nil)
            return
        }
        guard active == nil else { throw BridgeError.busy }
        if method == "pendingPurchase" {
            if let transaction, transaction.transactionState == .purchased, let order {
                reply(try proof(transaction, order: order), nil)
                return
            }
            guard transaction == nil, order == nil else { throw BridgeError.pending }
            reply(false, nil)
            return
        }
        guard order == nil, transaction == nil else { throw BridgeError.pending }
        guard let newOrder = params["orderId"] as? String, UUID(uuidString: newOrder) != nil else {
            throw BridgeError.invalid
        }
        guard SKPaymentQueue.canMakePayments() else {
            reply(nil, String(localized: "purchase.disabled"))
            return
        }
        active = (product, newOrder, account, reply)
        let lookup = SKProductsRequest(productIdentifiers: [product])
        lookup.delegate = self
        request = lookup
        lookup.start()
    }

    private func proof(_ transaction: SKPaymentTransaction, order: String) throws -> [String: String] {
        guard let identifier = transaction.transactionIdentifier,
              let url = Bundle.main.appStoreReceiptURL, let receipt = try? Data(contentsOf: url),
              !receipt.isEmpty else { throw BridgeError.receipt }
        return ["orderId": order, "appleTransactionId": identifier, "receiptData": receipt.base64EncodedString()]
    }

    private func forget(_ product: String) {
        defaults.removeObject(forKey: "moki.web.purchaseOwner." + product)
        defaults.removeObject(forKey: "moki.storekit.order." + product)
    }

    func productsRequest(_ request: SKProductsRequest, didReceive response: SKProductsResponse) {
        guard request === self.request, let active else { return }
        self.request = nil
        guard let product = response.products.first(where: { $0.productIdentifier == active.product }) else {
            self.active = nil
            active.reply(nil, String(localized: "purchase.unavailable"))
            return
        }
        // 先记录归属，再交给支付队列。进程中断后仍能找回原订单。
        defaults.set(active.account, forKey: "moki.web.purchaseOwner." + active.product)
        defaults.set(active.order, forKey: "moki.storekit.order." + active.product)
        queue.add(SKPayment(product: product))
    }

    func request(_ request: SKRequest, didFailWithError error: Error) {
        guard request === self.request else { return }
        self.request = nil
        active?.reply(nil, error.localizedDescription)
        active = nil
    }

    func paymentQueue(_ queue: SKPaymentQueue, updatedTransactions transactions: [SKPaymentTransaction]) {
        for transaction in transactions {
            let product = transaction.payment.productIdentifier
            let matches = active?.product == product && request == nil
            switch transaction.transactionState {
            case .purchased:
                guard matches, let active else { continue }
                self.active = nil
                do {
                    active.reply(try proof(transaction, order: active.order), nil)
                } catch {
                    active.reply(nil, error.localizedDescription)
                }
            case .failed:
                queue.finishTransaction(transaction)
                forget(product)
                guard matches else { continue }
                let cancelled = (transaction.error as? SKError)?.code == .paymentCancelled
                let message = transaction.error?.localizedDescription ?? BridgeError.invalid.localizedDescription
                active?.reply(nil, cancelled ? "cancelled" : message)
                active = nil
            case .deferred:
                guard matches else { continue }
                active?.reply(nil, BridgeError.pending.localizedDescription)
                active = nil
            case .restored:
                queue.finishTransaction(transaction)
            case .purchasing: break
            @unknown default: break
            }
        }
    }
}
