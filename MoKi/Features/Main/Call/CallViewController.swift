import RxCocoa
import RxSwift
import SnapKit
import UIKit

protocol CallCoordinating: AnyObject {
    func handleCallRoute(_ route: CallRoute)
}

final class CallViewController: BaseViewController<CallViewModel> {
    private weak var coordinator: CallCoordinating?
    private let imageLoader: RemoteImageLoading
    private let microphoneRelay = PublishRelay<Void>()
    private let cameraRelay = PublishRelay<Void>()
    private let switchCameraRelay = PublishRelay<Void>()
    private let endRelay = PublishRelay<Void>()
    private var avatarDisposeBag = DisposeBag()

    private let backgroundImageView: UIImageView = {
        let view = UIImageView()
        view.backgroundColor = AppTheme.fieldBackground
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        return view
    }()
    private let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
    private let dimmingView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.26)
        return view
    }()
    private let nameLabel: UILabel = {
        let label = UILabel()
        label.font = AppTheme.roundedFont(size: 34, weight: .bold)
        label.textColor = .white
        label.textAlignment = .center
        label.numberOfLines = 2
        label.adjustsFontForContentSizeCategory = true
        return label
    }()
    private let statusLabel: UILabel = {
        let label = UILabel()
        label.font = AppTheme.roundedFont(size: 20, weight: .regular)
        label.textColor = UIColor.white.withAlphaComponent(0.88)
        label.textAlignment = .center
        label.adjustsFontForContentSizeCategory = true
        return label
    }()
    private let titleStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 10
        return stack
    }()
    private let microphoneButton = CallViewController.makeControlButton(
        assetName: "call_mute_microphone",
        accessibilityLabel: "Silenciar micrófono"
    )
    private let cameraButton = CallViewController.makeControlButton(
        assetName: "call_turn_camera_off",
        accessibilityLabel: "Apagar cámara"
    )
    private let switchCameraButton = CallViewController.makeControlButton(
        assetName: "call_switch_camera",
        accessibilityLabel: "Cambiar cámara"
    )
    private let endButton = CallViewController.makeControlButton(
        assetName: "call_end",
        accessibilityLabel: "Finalizar llamada"
    )
    private let controlsStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .center
        stack.distribution = .equalSpacing
        return stack
    }()

    init(
        viewModel: CallViewModel,
        imageLoader: RemoteImageLoading,
        coordinator: CallCoordinating
    ) {
        self.imageLoader = imageLoader
        self.coordinator = coordinator
        super.init(viewModel: viewModel)
        modalPresentationStyle = .fullScreen
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func configureAppearance() {
        view.backgroundColor = AppTheme.background
    }

    override func buildViewHierarchy() {
        view.addSubview(backgroundImageView)
        view.addSubview(blurView)
        view.addSubview(dimmingView)

        [nameLabel, statusLabel].forEach(titleStack.addArrangedSubview)
        view.addSubview(titleStack)

        [microphoneButton, cameraButton, switchCameraButton, endButton]
            .forEach(controlsStack.addArrangedSubview)
        view.addSubview(controlsStack)
    }

    override func makeConstraints() {
        [backgroundImageView, blurView, dimmingView].forEach { background in
            background.snp.makeConstraints { $0.edges.equalToSuperview() }
        }
        titleStack.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(44)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
        }
        [microphoneButton, cameraButton, switchCameraButton, endButton].forEach { button in
            button.snp.makeConstraints { $0.width.height.equalTo(52) }
        }
        controlsStack.snp.makeConstraints { make in
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(38)
            make.bottom.equalTo(view.safeAreaLayoutGuide).inset(32)
        }
    }

    override func bindViewModel() {
        microphoneButton.rx.tap.bind(to: microphoneRelay).disposed(by: disposeBag)
        cameraButton.rx.tap.bind(to: cameraRelay).disposed(by: disposeBag)
        switchCameraButton.rx.tap.bind(to: switchCameraRelay).disposed(by: disposeBag)
        endButton.rx.tap.bind(to: endRelay).disposed(by: disposeBag)

        let output = viewModel.transform(input: CallViewModel.Input(
            load: .just(()),
            microphoneTapped: microphoneRelay.asObservable(),
            cameraTapped: cameraRelay.asObservable(),
            switchCameraTapped: switchCameraRelay.asObservable(),
            endTapped: endRelay.asObservable()
        ))
        output.subject
            .drive(with: self) { owner, subject in owner.render(subject) }
            .disposed(by: disposeBag)
        output.isMicrophoneMuted
            .drive(with: self) { owner, isMuted in
                let assetName = isMuted
                    ? "call_unmute_microphone"
                    : "call_mute_microphone"
                owner.microphoneButton.setImage(
                    UIImage(named: assetName)?.withRenderingMode(.alwaysOriginal),
                    for: .normal
                )
                owner.microphoneButton.accessibilityLabel = isMuted
                    ? "Activar micrófono"
                    : "Silenciar micrófono"
            }
            .disposed(by: disposeBag)
        output.isCameraEnabled
            .drive(with: self) { owner, isEnabled in
                let assetName = isEnabled ? "call_turn_camera_off" : "call_turn_camera_on"
                owner.cameraButton.setImage(
                    UIImage(named: assetName)?.withRenderingMode(.alwaysOriginal),
                    for: .normal
                )
                owner.cameraButton.accessibilityLabel = isEnabled
                    ? "Apagar cámara"
                    : "Encender cámara"
            }
            .disposed(by: disposeBag)
        output.statusText
            .drive(statusLabel.rx.text)
            .disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in owner.showToast(message: message) }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in owner.coordinator?.handleCallRoute(route) }
            .disposed(by: disposeBag)
    }

    private func render(_ subject: UserActionSubject) {
        nameLabel.text = subject.name
        loadAvatar(subject.avatarURL)
    }

    private func loadAvatar(_ url: URL?) {
        avatarDisposeBag = DisposeBag()
        backgroundImageView.image = nil
        guard let url else { return }
        imageLoader.loadImage(from: url)
            .observe(on: MainScheduler.instance)
            .subscribe(with: self, onSuccess: { owner, image in
                owner.backgroundImageView.image = image
            })
            .disposed(by: avatarDisposeBag)
    }

    private static func makeControlButton(
        assetName: String,
        accessibilityLabel: String
    ) -> UIButton {
        let button = UIButton(type: .custom)
        button.setImage(
            UIImage(named: assetName)?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        button.accessibilityLabel = accessibilityLabel
        return button
    }
}
