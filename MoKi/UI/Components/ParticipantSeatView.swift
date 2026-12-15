import UIKit
import SnapKit
import RxSwift

final class ParticipantSeatView: UIView {
    enum Style: Equatable {
        case currentUser
        case member
        case empty
    }

    private let imageLoader: RemoteImageLoading
    private let imageDisposable = SerialDisposable()
    private var avatarURL: URL?

    private let avatarContainer: UIView = {
        let view = UIView()
        view.backgroundColor = AppTheme.accent.withAlphaComponent(0.38)
        view.layer.cornerRadius = 27
        return view
    }()
    private let avatarView: UIImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFill
        view.backgroundColor = .systemPurple
        view.layer.cornerRadius = 25
        view.layer.masksToBounds = true
        view.layer.borderWidth = 2
        return view
    }()
    private let initialsLabel: UILabel = {
        let label = UILabel()
        label.textAlignment = .center
        label.textColor = .white
        label.font = AppTheme.roundedFont(size: 20, weight: .bold)
        return label
    }()
    private let nameLabel: UILabel = {
        let label = UILabel()
        label.textAlignment = .center
        label.textColor = .white
        label.font = AppTheme.roundedFont(size: 12, weight: .medium)
        label.lineBreakMode = .byTruncatingTail
        return label
    }()
    private let nameContainer: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor(
            red: 0.17,
            green: 0.11,
            blue: 0.18,
            alpha: 0.92
        )
        view.layer.cornerRadius = 10
        return view
    }()
    private let emptySeatView: UIImageView = {
        let view = UIImageView(
            image: UIImage(named: "discover_empty_seat")?.withRenderingMode(.alwaysOriginal)
        )
        view.contentMode = .scaleAspectFit
        return view
    }()

    init(imageLoader: RemoteImageLoading) {
        self.imageLoader = imageLoader
        super.init(frame: .zero)
        clipsToBounds = false
        buildViewHierarchy()
        makeConstraints()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    func update(style: Style, name: String?, avatarURL: URL?) {
        let isEmpty = style == .empty
        avatarContainer.isHidden = isEmpty
        nameContainer.isHidden = isEmpty
        emptySeatView.isHidden = !isEmpty

        let displayedName = style == .currentUser ? "Tú" : (name ?? "Invitado")
        nameLabel.text = displayedName
        initialsLabel.text = displayedName.first.map { String($0).uppercased() } ?? "?"
        initialsLabel.isHidden = false
        avatarView.image = nil

        switch style {
        case .currentUser:
            avatarContainer.backgroundColor = AppTheme.gradientStart.withAlphaComponent(0.42)
            avatarView.layer.borderColor = AppTheme.gradientStart.cgColor
            nameContainer.backgroundColor = AppTheme.gradientStart
        case .member:
            avatarContainer.backgroundColor = AppTheme.accent.withAlphaComponent(0.38)
            avatarView.layer.borderColor = AppTheme.accent.withAlphaComponent(0.7).cgColor
            nameContainer.backgroundColor = UIColor(
                red: 0.17,
                green: 0.11,
                blue: 0.18,
                alpha: 0.92
            )
        case .empty:
            break
        }

        bringSubviewToFront(nameContainer)
        guard !isEmpty, avatarURL != self.avatarURL else { return }
        self.avatarURL = avatarURL
        imageDisposable.disposable = Disposables.create()
        guard let avatarURL else { return }
        imageDisposable.disposable = imageLoader.loadImage(from: avatarURL)
            .subscribe(with: self, onSuccess: { owner, image in
                guard owner.avatarURL == avatarURL else { return }
                owner.avatarView.image = image
                owner.initialsLabel.isHidden = true
                owner.bringSubviewToFront(owner.nameContainer)
            })
    }

    private func buildViewHierarchy() {
        addSubview(emptySeatView)
        addSubview(avatarContainer)
        avatarContainer.addSubview(avatarView)
        avatarView.addSubview(initialsLabel)
        addSubview(nameContainer)
        nameContainer.addSubview(nameLabel)
    }

    private func makeConstraints() {
        snp.makeConstraints { $0.width.height.equalTo(74) }
        avatarContainer.snp.makeConstraints { make in
            make.top.centerX.equalToSuperview()
            make.width.height.equalTo(54)
        }
        avatarView.snp.makeConstraints { $0.edges.equalToSuperview().inset(2) }
        initialsLabel.snp.makeConstraints { $0.edges.equalToSuperview() }
        nameContainer.snp.makeConstraints { make in
            make.top.equalTo(avatarContainer.snp.bottom).offset(-4)
            make.centerX.equalToSuperview()
            make.bottom.equalToSuperview().inset(4)
            make.height.equalTo(20)
            make.width.greaterThanOrEqualTo(48)
            make.width.lessThanOrEqualTo(110)
        }
        nameLabel.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview().inset(8)
            make.centerY.equalToSuperview()
        }
        emptySeatView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.height.equalTo(66)
        }
    }
}
