import AVFoundation
import Photos
import RxSwift

protocol MediaPermissionAuthorizing {
    func requestPhotoLibraryAccess() -> Single<Bool>
    func requestVideoCallAccess() -> Single<Bool>
}

final class MediaPermissionService: MediaPermissionAuthorizing {
    func requestPhotoLibraryAccess() -> Single<Bool> {
        switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
        case .authorized, .limited:
            return .just(true)
        case .denied, .restricted:
            return .just(false)
        case .notDetermined:
            return Single.create { observer in
                PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
                    observer(.success(status == .authorized || status == .limited))
                }
                return Disposables.create()
            }
        @unknown default:
            return .just(false)
        }
    }

    func requestVideoCallAccess() -> Single<Bool> {
        Self.requestCaptureAccess(for: .video)
            .flatMap { cameraGranted in
                Self.requestCaptureAccess(for: .audio)
                    .map { microphoneGranted in
                        cameraGranted && microphoneGranted
                    }
            }
    }

    private static func requestCaptureAccess(for mediaType: AVMediaType) -> Single<Bool> {
        switch AVCaptureDevice.authorizationStatus(for: mediaType) {
        case .authorized:
            return .just(true)
        case .denied, .restricted:
            return .just(false)
        case .notDetermined:
            return Single.create { observer in
                AVCaptureDevice.requestAccess(for: mediaType) { granted in
                    observer(.success(granted))
                }
                return Disposables.create()
            }
        @unknown default:
            return .just(false)
        }
    }
}
