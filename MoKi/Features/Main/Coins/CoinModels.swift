import Foundation

struct CoinOverview: Equatable {
    let balance: Int
    let purchaseOptions: [CoinPurchaseOption]
}

struct CoinPurchaseOption: Equatable {
    let code: String
    let title: String
    let amountCoins: Int
    let priceDisplay: String
}

struct CoinPurchaseOrder: Equatable {
    let id: UUID
    let productIdentifier: String
    let amountCoins: Int
}

struct CoinPurchaseResult: Equatable {
    let balance: Int
    let creditedCoins: Int
}

struct CoinActivityRecord: Equatable {
    enum Kind: Equatable {
        case purchase
        case gift
    }

    let id: String
    let amount: Int
    let kind: Kind
    let createdAt: String
    let giftName: String?
    let recipientName: String?
}

struct CoinOverviewDTO: Decodable {
    let balanceCoins: Int
    let purchaseOptions: [CoinPurchaseOptionDTO]
}

struct CoinPurchaseOptionDTO: Decodable {
    let code: String
    let title: String
    let amountCoins: Int
    let priceDisplay: String
}

struct CoinPurchaseOrderDTO: Decodable {
    let orderId: UUID
    let productId: String
    let amountCoins: Int
}

struct CoinPurchaseResponseDTO: Decodable {
    let balanceCoins: Int
    let creditedCoins: Int
    let verified: Bool
    let appleTransactionId: String
}

struct CoinActivityResponseDTO: Decodable {
    let items: [CoinActivityItemDTO]
}

struct CoinActivityItemDTO: Decodable {
    let id: String
    let kind: String
    let amountCoins: Int
    let createdAt: String
    let giftName: String?
    let recipientName: String?
}

