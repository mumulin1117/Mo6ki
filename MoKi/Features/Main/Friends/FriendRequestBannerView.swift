import UIKit
import SnapKit
import RxCocoa
import RxSwift

final class FriendRequestBannerView: UIView {
    private let imageLoader: RemoteImageLoading
    private let eyebrowLabel: UILabel = {
        let label = UILabel()
        label.text = "NUEVA CONEXIÓN"
        label.textColor = AppTheme.accent
        label.font = AppTheme.roundedFont(size: 13, weight: .bold)
        label.letterSpacing = 1.1
        return label
    }()
    private let unreadDot: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor(red: 1, green: 0.27, blue: 0.58, alpha: 1)
        view.layer.cornerRadius = 3
        return view
    }()
    private let avatarView: UIImageView = {
        let view = UIImageView()
        view.backgroundColor = AppTheme.fieldBackground
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.layer.cornerRadius = 22
        return view
    }()
    private let nameLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 16, weight: .bold)
        return label
    }()
    private let messageLabel: UILabel = {
        let label = UILabel()
        label.text = "Quiere ser tu amigo"
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 14, weight: .regular)
        return label
    }()
    private let acceptButton = GradientButton(
        title: "Aceptar",
        icon: UIImage(named: "action_checkmark")?.withRenderingMode(.alwaysOriginal)
    )
    private let dismissButton: UIButton = {
        var configuration = UIButton.Configuration.plain()
        configuration.title = "Ahora no"
        configuration.image = UIImage(named: "friend_request_reject")?
            .withRenderingMode(.alwaysOriginal)
        configuration.imagePadding = 10
        configuration.cornerStyle = .capsule
        configuration.baseForegroundColor = UIColor(
            red: 221 / 255,
            green: 209 / 255,
            blue: 217 / 255,
            alpha: 1
        )
        let button = UIButton(configuration: configuration)
        button.titleLabel?.font = AppTheme.roundedFont(size: 16, weight: .medium)
        button.layer.borderWidth = 1
        button.layer.borderColor = UIColor(
            red: 117 / 255,
            green: 96 / 255,
            blue: 108 / 255,
            alpha: 1
        ).cgColor
        button.layer.cornerCurve = .circular
        button.clipsToBounds = true
        return button
    }()
    private var imageDisposeBag = DisposeBag()

    var acceptTap: ControlEvent<Void> { acceptButton.rx.tap }
    var dismissTap: ControlEvent<Void> { dismissButton.rx.tap }

    init(imageLoader: RemoteImageLoading) {
        self.imageLoader = imageLoader
        super.init(frame: .zero)

        backgroundColor = UIColor(red: 0.24, green: 0.16, blue: 0.21, alpha: 1)
        layer.cornerRadius = 22
        layer.borderWidth = 1
        layer.borderColor = AppTheme.accent.withAlphaComponent(0.32).cgColor

        let header = UIStackView(arrangedSubviews: [eyebrowLabel, unreadDot])
        header.axis = .horizontal
        header.alignment = .center
        header.distribution = .equalSpacing

        let identityLabels = UIStackView(arrangedSubviews: [nameLabel, messageLabel])
        identityLabels.axis = .vertical
        identityLabels.spacing = 4

        let identity = UIStackView(arrangedSubviews: [avatarView, identityLabels])
        identity.axis = .horizontal
        identity.alignment = .center
        identity.spacing = 12

        let actions = UIStackView(arrangedSubviews: [acceptButton, dismissButton])
        actions.axis = .horizontal
        actions.distribution = .fillEqually
        actions.spacing = 10

        let content = UIStackView(arrangedSubviews: [header, identity, actions])
        content.axis = .vertical
        content.spacing = 15
        addSubview(content)
        content.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }
        unreadDot.snp.makeConstraints { make in
            make.width.height.equalTo(6)
        }
        avatarView.snp.makeConstraints { make in
            make.width.height.equalTo(44)
        }
        [acceptButton, dismissButton].forEach { button in
            button.snp.makeConstraints { make in
                make.height.equalTo(50)
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        dismissButton.layer.cornerRadius = dismissButton.bounds.height / 2
    }

    func configure(with request: IncomingFriendRequest) {
        nameLabel.text = request.requester.name
        avatarView.image = nil
        imageDisposeBag = DisposeBag()
        guard let avatarURL = request.requester.avatarUrl else { return }
        imageLoader.loadImage(from: avatarURL)
            .observe(on: MainScheduler.instance)
            .subscribe(with: self, onSuccess: { owner, image in
                owner.avatarView.image = image
            })
            .disposed(by: imageDisposeBag)
    }

    func setActionLoading(_ isLoading: Bool) {
        acceptButton.isEnabled = !isLoading
        dismissButton.isEnabled = !isLoading
    }
}

private extension UILabel {
    var letterSpacing: CGFloat {
        get { 0 }
        set {
            guard let text else { return }
            attributedText = NSAttributedString(
                string: text,
                attributes: [.kern: newValue]
            )
        }
    }
}
