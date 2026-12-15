import Foundation
import Moya
import RxMoya
import RxSwift

protocol CoinRepositoryType: AnyObject {
    func loadOverview() -> Single<CoinOverview>
    func createPurchaseOrder(productIdentifier: String) -> Single<CoinPurchaseOrder>
    func completePurchase(proof: StoreKitPurchaseProof) -> Single<CoinPurchaseResult>
    func loadActivity() -> Single<[CoinActivityRecord]>
}

final class CoinRepository: CoinRepositoryType {
    private let provider: MoyaProvider<CoinAPI>

    init(provider: MoyaProvider<CoinAPI>) {
        self.provider = provider
    }

    func loadOverview() -> Single<CoinOverview> {
        provider.rx.request(.overview)
            .map(CoinOverviewDTO.self)
            .map { dto in
                CoinOverview(
                    balance: dto.balanceCoins,
                    purchaseOptions: dto.purchaseOptions.map { option in
                        CoinPurchaseOption(
                            code: option.code,
                            title: option.title,
                            amountCoins: option.amountCoins,
                            priceDisplay: option.priceDisplay
                        )
                    }
                )
            }
            .catch { .error(NetworkError.map($0)) }
    }

    func createPurchaseOrder(
        productIdentifier: String
    ) -> Single<CoinPurchaseOrder> {
        provider.rx.request(.createPurchaseOrder(productIdentifier: productIdentifier))
            .map(CoinPurchaseOrderDTO.self)
            .map { dto in
                CoinPurchaseOrder(
                    id: dto.orderId,
                    productIdentifier: dto.productId,
                    amountCoins: dto.amountCoins
                )
            }
            .catch { .error(NetworkError.map($0)) }
    }

    func completePurchase(
        proof: StoreKitPurchaseProof
    ) -> Single<CoinPurchaseResult> {
        provider.rx.request(.completePurchase(
            orderID: proof.orderID,
            proof: proof
        ))
        .map(CoinPurchaseResponseDTO.self)
        .map { dto in
            CoinPurchaseResult(
                balance: dto.balanceCoins,
                creditedCoins: dto.creditedCoins
            )
        }
        .catch { .error(NetworkError.map($0)) }
    }

    func loadActivity() -> Single<[CoinActivityRecord]> {
        provider.rx.request(.activity(limit: 100))
            .map(CoinActivityResponseDTO.self)
            .map { response in
                response.items.compactMap { item in
                    let kind: CoinActivityRecord.Kind
                    switch item.kind {
                    case "purchase": kind = .purchase
                    case "gift": kind = .gift
                    default: return nil
                    }
                    return CoinActivityRecord(
                        id: item.id,
                        amount: item.amountCoins,
                        kind: kind,
                        createdAt: item.createdAt,
                        giftName: item.giftName,
                        recipientName: item.recipientName
                    )
                }
            }
            .catch { .error(NetworkError.map($0)) }
    }
}

