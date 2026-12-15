import Foundation

struct GiftCatalogDTO: Decodable {
    let balanceCoins: Int
    let gifts: [GiftDTO]
}

struct GiftDTO: Decodable {
    let id: Int
    let code: String
    let name: String
    let priceCoins: Int
    let imageUrl: URL
}

struct VirtualGift: Codable, Equatable {
    let id: Int
    let code: String
    let name: String
    let priceCoins: Int
    let imageURL: URL
}

struct GiftCatalog: Equatable {
    let balanceCoins: Int
    let gifts: [VirtualGift]
}

extension VirtualGift {
    init(dto: GiftDTO) {
        id = dto.id
        code = dto.code
        name = dto.name
        priceCoins = dto.priceCoins
        imageURL = dto.imageUrl
    }
}
