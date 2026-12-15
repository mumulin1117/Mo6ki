import UIKit
import SnapKit
import RxSwift

final class FriendPersonCardView: UIControl {
    enum Style: Equatable {
        case friend
        case tablemate
    }

    private let imageLoader: RemoteImageLoading
    private let imageView: UIImageView = {
        let view = UIImageView()
        view.backgroundColor = AppTheme.fieldBackground
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        return view
    }()
    private let gradientView = FriendCardGradientView()
    private let badgeLabel: UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.font = AppTheme.roundedFont(size: 14, weight: .medium)
        label.backgroundColor = UIColor.black.withAlphaComponent(0.54)
        label.layer.cornerRadius = 14
        label.clipsToBounds = true
        label.textAlignment = .center
        return label
    }()
    private let nameLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 18, weight: .bold)
        label.numberOfLines = 2
        return label
    }()
    private let detailIconView: UIImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        return view
    }()
    private let detailLabel: UILabel = {
        let label = UILabel()
        label.textColor = UIColor.white.withAlphaComponent(0.82)
        label.font = AppTheme.roundedFont(size: 15, weight: .regular)
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }()
    private let disclosureView: UIImageView = {
        let view = UIImageView(
            image: UIImage(named: "friend_tablemate_disclosure")?
                .withRenderingMode(.alwaysOriginal)
        )
        view.contentMode = .scaleAspectFit
        return view
    }()
    private let detailStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 7
        return stack
    }()
    private let textStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        return stack
    }()
    private var imageDisposeBag = DisposeBag()

    init(imageLoader: RemoteImageLoading) {
        self.imageLoader = imageLoader
        super.init(frame: .zero)

        clipsToBounds = true
        layer.cornerRadius = 24
        layer.borderWidth = 1
        layer.borderColor = AppTheme.fieldBorder.withAlphaComponent(0.7).cgColor

        detailStack.addArrangedSubview(detailIconView)
        detailStack.addArrangedSubview(detailLabel)
        detailStack.addArrangedSubview(disclosureView)
        textStack.addArrangedSubview(nameLabel)
        textStack.addArrangedSubview(detailStack)
        [imageView, gradientView, badgeLabel, textStack].forEach(addSubview)

        imageView.snp.makeConstraints { $0.edges.equalToSuperview() }
        gradientView.snp.makeConstraints { $0.edges.equalToSuperview() }
        badgeLabel.snp.makeConstraints { make in
            make.top.leading.equalToSuperview().inset(12)
            make.height.equalTo(28)
            make.width.greaterThanOrEqualTo(82)
        }
        textStack.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview().inset(13)
            make.bottom.equalToSuperview().inset(14)
        }
        detailIconView.snp.makeConstraints { make in
            make.width.height.equalTo(22)
        }
        disclosureView.snp.makeConstraints { make in
            make.width.height.equalTo(16)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    func configure(with person: FriendPerson, style: Style) {
        accessibilityLabel = person.name
        nameLabel.text = person.name
        imageView.image = nil
        imageDisposeBag = DisposeBag()

        if let avatarURL = person.avatarUrl {
            imageLoader.loadImage(from: avatarURL)
                .observe(on: MainScheduler.instance)
                .subscribe(with: self, onSuccess: { owner, image in
                    owner.imageView.image = image
                })
                .disposed(by: imageDisposeBag)
        }

        switch style {
        case .friend:
            badgeLabel.isHidden = false
            badgeLabel.text = "  ✓ Amistad  "
            detailIconView.isHidden = person.interestIconUrl == nil
            disclosureView.isHidden = true
            detailLabel.text = person.interestName ?? "Amistad"
            detailLabel.textColor = UIColor.white.withAlphaComponent(0.82)
            loadInterestIcon(from: person.interestIconUrl)
        case .tablemate:
            badgeLabel.isHidden = true
            detailIconView.isHidden = true
            disclosureView.isHidden = false
            detailLabel.text = person.relationship == .outgoingRequest
                ? "Solicitud enviada"
                : "Ver perfil"
            detailLabel.textColor = UIColor(
                red: 234 / 255,
                green: 219 / 255,
                blue: 227 / 255,
                alpha: 1
            )
        }
    }

    override var isHighlighted: Bool {
        didSet {
            UIView.animate(
                withDuration: 0.16,
                delay: 0,
                options: [.beginFromCurrentState, .allowUserInteraction]
            ) {
                self.transform = self.isHighlighted
                    ? CGAffineTransform(scaleX: 0.98, y: 0.98)
                    : .identity
                self.alpha = self.isHighlighted ? 0.84 : 1
            }
        }
    }

    private func loadInterestIcon(from url: URL?) {
        detailIconView.image = nil
        guard let url else { return }
        imageLoader.loadImage(from: url)
            .observe(on: MainScheduler.instance)
            .subscribe(with: self, onSuccess: { owner, image in
                owner.detailIconView.image = image.withRenderingMode(.alwaysOriginal)
            })
            .disposed(by: imageDisposeBag)
    }
}

private final class FriendCardGradientView: UIView {
    private let gradientLayer = CAGradientLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        gradientLayer.colors = [
            UIColor.clear.cgColor,
            UIColor.black.withAlphaComponent(0.08).cgColor,
            UIColor.black.withAlphaComponent(0.9).cgColor
        ]
        gradientLayer.locations = [0.42, 0.62, 1]
        layer.addSublayer(gradientLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradientLayer.frame = bounds
    }
}
