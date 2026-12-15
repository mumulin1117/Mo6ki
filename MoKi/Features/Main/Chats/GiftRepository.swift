import Moya
import RxMoya
import RxSwift

protocol GiftRepositoryType: AnyObject {
    func loadCatalog() -> Single<GiftCatalog>
}

final class GiftRepository: GiftRepositoryType {
    private let provider: MoyaProvider<GiftAPI>

    init(provider: MoyaProvider<GiftAPI>) {
        self.provider = provider
    }

    func loadCatalog() -> Single<GiftCatalog> {
        provider.rx.request(.catalog)
            .map(GiftCatalogDTO.self)
            .map { dto in
                GiftCatalog(
                    balanceCoins: dto.balanceCoins,
                    gifts: dto.gifts.map(VirtualGift.init(dto:))
                )
            }
            .catch { .error(NetworkError.map($0)) }
    }
}
