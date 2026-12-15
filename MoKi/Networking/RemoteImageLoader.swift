import Foundation
import Alamofire
import Kingfisher
import Moya
import RxMoya
import RxSwift
import UIKit

struct RemoteImageAPI: TargetType {
    let url: URL

    var baseURL: URL {
        var components = URLComponents()
        components.scheme = url.scheme
        components.host = url.host
        components.port = url.port
        return components.url ?? url
    }

    var path: String { url.path }
    var method: Moya.Method { .get }
    var task: Task { .requestPlain }
    var headers: [String: String]? { ["Accept": "image/*"] }
    var validationType: ValidationType { .successCodes }
    var sampleData: Data { Data() }
}

protocol RemoteImageLoading: AnyObject {
    func loadImage(from url: URL) -> Single<UIImage>
}

final class RemoteImageLoader: RemoteImageLoading {
    private let provider: MoyaProvider<RemoteImageAPI>
    private let cache: ImageCache

    init(
        provider: MoyaProvider<RemoteImageAPI>,
        cache: ImageCache = ImageCache(name: "MoKi.RemoteImages")
    ) {
        self.provider = provider
        self.cache = cache
    }

    func loadImage(from url: URL) -> Single<UIImage> {
        let cacheKey = url.absoluteString
        return cachedImage(forKey: cacheKey)
            .catchAndReturn(nil)
            .flatMap { [provider, cache] image -> Single<UIImage> in
                guard let image else {
                    return provider.rx.request(RemoteImageAPI(url: url))
                        .map { response -> LoadedRemoteImage in
                            guard let image = UIImage(data: response.data) else {
                                throw NetworkError.decoding(RemoteImageDecodingError.invalidData)
                            }
                            return LoadedRemoteImage(image: image, data: response.data)
                        }
                        .do(onSuccess: { loadedImage in
                            cache.store(
                                loadedImage.image,
                                original: loadedImage.data,
                                forKey: cacheKey
                            )
                        })
                        .map(\.image)
                        .catch { .error(NetworkError.map($0)) }
                }
                return .just(image)
            }
    }

    private func cachedImage(forKey key: String) -> Single<UIImage?> {
        let cache = cache
        return Single.create { observer in
            cache.retrieveImage(forKey: key) { result in
                switch result {
                case let .success(cacheResult):
                    observer(.success(cacheResult.image))
                case let .failure(error):
                    observer(.failure(error))
                }
            }
            return Disposables.create()
        }
    }
}

private struct LoadedRemoteImage {
    let image: UIImage
    let data: Data
}

private enum RemoteImageDecodingError: LocalizedError {
    case invalidData

    var errorDescription: String? { "El servidor devolvió una imagen no válida." }
}
