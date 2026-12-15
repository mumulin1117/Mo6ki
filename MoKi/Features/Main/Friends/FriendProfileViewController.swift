import UIKit
import SnapKit
import RxCocoa
import RxSwift

protocol FriendProfileCoordinating: AnyObject {
    func handleFriendProfileRoute(_ route: FriendProfileRoute)
}

final class FriendProfileViewController: BaseViewController<FriendProfileViewModel> {
    private let imageLoader: RemoteImageLoading
    private weak var coordinator: FriendProfileCoordinating?
    private let loadRelay = PublishRelay<Void>()
    private let addFriendRelay = PublishRelay<Void>()
    private let actionRelay = PublishRelay<FriendProfileViewModel.Action>()
    private var avatarDisposeBag = DisposeBag()

    private let scrollView: UIScrollView = {
        let view = UIScrollView()
        view.alwaysBounceVertical = true
        view.showsVerticalScrollIndicator = false
        return view
    }()
    private let contentStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        return stack
    }()
    private let avatarView: UIImageView = {
        let view = UIImageView()
        view.backgroundColor = AppTheme.fieldBackground
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.layer.cornerRadius = 34
        return view
    }()
    private let nameLabel = FriendProfileViewController.makeLabel(size: 34, weight: .bold)
    private let friendBadge = FriendBadgeView()
    private let metadataLabel = FriendProfileViewController.makeLabel(
        size: 20,
        weight: .regular,
        color: AppTheme.secondaryText
    )
    private let bioLabel: UILabel = {
        let label = FriendProfileViewController.makeLabel(
            size: 19,
            weight: .regular,
            color: UIColor(red: 0.82, green: 0.80, blue: 0.82, alpha: 1)
        )
        label.numberOfLines = 0
        return label
    }()
    private let interestsTitleLabel: UILabel = {
        let label = FriendProfileViewController.makeLabel(size: 19, weight: .bold)
        label.text = "Intereses"
        return label
    }()
    private let interestsView: FriendProfileInterestFlowView
    private let blockedNoticeView = BlockedProfileNoticeView()
    private let friendContentStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        return stack
    }()
    private let dinnersRow = FriendProfileActionRow(
        assetName: "friend_profile_dinners",
        title: "0 cenas juntos",
        subtitle: "Pequeños momentos a los que vale la pena volver"
    )
    private let inviteRow = FriendProfileActionRow(
        assetName: "friend_profile_invite",
        title: "Invitar a cenar",
        subtitle: nil
    )
    private let friendActionsStack = UIStackView()
    private let friendActionsContainer: UIView = {
        let view = UIView()
        view.backgroundColor = AppTheme.background
        view.isHidden = true
        return view
    }()
    private let messageButton = FriendProfileActionButton(
        title: "Mensaje",
        style: .gradient,
        assetName: "friend_profile_message"
    )
    private let videoButton = FriendProfileActionButton(
        title: "Video",
        style: .accentOutline,
        assetName: "friend_profile_video"
    )
    private let nonFriendContentStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 16
        return stack
    }()
    private let addFriendButton = FriendProfileActionButton(
        title: "Agregar amistad",
        style: .gradient,
        assetName: "friend_profile_add",
        iconPlacement: .trailing
    )
    private let lockNoteLabel: UILabel = {
        let label = FriendProfileViewController.makeLabel(
            size: 17,
            weight: .regular,
            color: AppTheme.secondaryText
        )
        label.text = "Los mensajes y regalos se habilitan cuando acepten tu solicitud."
        label.numberOfLines = 0
        return label
    }()
    private let loadingIndicator: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .large)
        view.color = AppTheme.primaryText
        view.hidesWhenStopped = true
        return view
    }()

    init(
        viewModel: FriendProfileViewModel,
        imageLoader: RemoteImageLoading,
        coordinator: FriendProfileCoordinating
    ) {
        self.imageLoader = imageLoader
        self.coordinator = coordinator
        interestsView = FriendProfileInterestFlowView(imageLoader: imageLoader)
        super.init(viewModel: viewModel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func configureAppearance() {
        view.backgroundColor = AppTheme.background
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.title = ""
        let moreButton = UIButton(type: .custom)
        moreButton.setImage(
            UIImage(named: "friend_profile_more")?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        moreButton.accessibilityLabel = "Más opciones"
        moreButton.snp.makeConstraints {
            $0.width.equalTo(44)
            $0.height.equalTo(36)
        }
        moreButton.rx.controlEvent(.touchUpInside)
            .map { FriendProfileViewModel.Action.more }
            .bind(to: actionRelay)
            .disposed(by: disposeBag)
        navigationItem.rightBarButtonItem = UIBarButtonItem(customView: moreButton)

        friendActionsStack.axis = .horizontal
        friendActionsStack.alignment = .fill
        friendActionsStack.distribution = .fill
        friendActionsStack.spacing = 10
    }

    override func buildViewHierarchy() {
        view.addSubview(scrollView)
        scrollView.addSubview(contentStack)
        view.addSubview(friendActionsContainer)
        view.addSubview(loadingIndicator)

        let nameRow = UIStackView(arrangedSubviews: [nameLabel, UIView(), friendBadge])
        nameRow.axis = .horizontal
        nameRow.alignment = .center
        nameRow.spacing = 12

        [
            avatarView,
            nameRow,
            metadataLabel,
            bioLabel,
            interestsTitleLabel,
            interestsView,
            blockedNoticeView,
            friendContentStack,
            nonFriendContentStack
        ].forEach(contentStack.addArrangedSubview)

        contentStack.setCustomSpacing(22, after: avatarView)
        contentStack.setCustomSpacing(12, after: nameRow)
        contentStack.setCustomSpacing(28, after: metadataLabel)
        contentStack.setCustomSpacing(28, after: bioLabel)
        contentStack.setCustomSpacing(14, after: interestsTitleLabel)
        contentStack.setCustomSpacing(30, after: interestsView)
        blockedNoticeView.isHidden = true

        friendContentStack.addArrangedSubview(dinnersRow)
        friendContentStack.addArrangedSubview(Self.makeDivider())
        friendContentStack.addArrangedSubview(inviteRow)
        friendContentStack.addArrangedSubview(Self.makeDivider())
        [messageButton, videoButton].forEach(friendActionsStack.addArrangedSubview)
        let actionsDivider = Self.makeDivider()
        friendActionsContainer.addSubview(actionsDivider)
        friendActionsContainer.addSubview(friendActionsStack)
        actionsDivider.snp.makeConstraints { make in
            make.top.leading.trailing.equalToSuperview()
        }
        friendActionsStack.snp.makeConstraints { make in
            make.top.equalTo(actionsDivider.snp.bottom).offset(16)
            make.leading.trailing.bottom.equalToSuperview()
        }

        nonFriendContentStack.addArrangedSubview(addFriendButton)
        nonFriendContentStack.addArrangedSubview(lockNoteLabel)
    }

    override func makeConstraints() {
        scrollView.snp.makeConstraints { $0.edges.equalTo(view.safeAreaLayoutGuide) }
        contentStack.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide).inset(
                UIEdgeInsets(top: 16, left: 24, bottom: 34, right: 24)
            )
            make.width.equalTo(scrollView.frameLayoutGuide).inset(24)
        }
        avatarView.snp.makeConstraints { make in
            make.height.equalTo(avatarView.snp.width).multipliedBy(0.96)
        }
        [messageButton, videoButton, addFriendButton].forEach { button in
            button.snp.makeConstraints { $0.height.equalTo(56) }
        }
        messageButton.snp.makeConstraints { make in
            make.width.equalTo(videoButton)
        }
        friendActionsContainer.snp.makeConstraints { make in
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
            make.bottom.equalTo(view.safeAreaLayoutGuide).inset(16)
        }
        loadingIndicator.snp.makeConstraints { $0.center.equalTo(view.safeAreaLayoutGuide) }
    }

    override func bindViewModel() {
        addFriendButton.rx.controlEvent(.touchUpInside)
            .bind(to: addFriendRelay)
            .disposed(by: disposeBag)
        bind(dinnersRow, action: .dinners)
        bind(inviteRow, action: .invite)
        bind(messageButton, action: .message)
        bind(videoButton, action: .video)

        let output = viewModel.transform(
            input: .init(
                load: loadRelay.asObservable(),
                addFriendTapped: addFriendRelay.asObservable(),
                actionTapped: actionRelay.asObservable()
            )
        )
        output.profile
            .compactMap { $0 }
            .drive(with: self) { owner, profile in owner.update(profile) }
            .disposed(by: disposeBag)
        output.isLoading
            .drive(loadingIndicator.rx.isAnimating)
            .disposed(by: disposeBag)
        output.isActionLoading
            .drive(with: self) { owner, loading in
                owner.addFriendButton.isEnabled = !loading
            }
            .disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in owner.showToast(message: message) }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                owner.coordinator?.handleFriendProfileRoute(route)
            }
            .disposed(by: disposeBag)

        loadRelay.accept(())
    }

    private func update(_ profile: FriendProfileDetails) {
        nameLabel.text = profile.name
        metadataLabel.text = [profile.age.map(String.init), profile.cityName]
            .compactMap { $0 }
            .joined(separator: " · ")
        metadataLabel.isHidden = metadataLabel.text?.isEmpty != false
        bioLabel.text = profile.bio
        bioLabel.isHidden = profile.bio?.isEmpty != false
        interestsView.update(profile.interests)
        let isFriend = profile.relationship == .friend
        let isBlocked = profile.relationship == .blocked
        friendBadge.isHidden = !isFriend
        friendContentStack.isHidden = !isFriend
        friendActionsContainer.isHidden = !isFriend
        nonFriendContentStack.isHidden = isFriend || isBlocked
        blockedNoticeView.isHidden = !isBlocked
        scrollView.contentInset.bottom = isFriend ? 104 : 0
        scrollView.verticalScrollIndicatorInsets.bottom = isFriend ? 104 : 0
        dinnersRow.update(
            title: "\(profile.dinnersTogether) "
                + (profile.dinnersTogether == 1 ? "cena juntos" : "cenas juntos")
        )
        addFriendButton.updateTitle(
            profile.relationship == .outgoingRequest ? "Retirar solicitud" : "Agregar amistad"
        )
        addFriendButton.isEnabled = true
        loadAvatar(profile.avatarUrl)
    }

    private func loadAvatar(_ url: URL?) {
        avatarDisposeBag = DisposeBag()
        avatarView.image = nil
        guard let url else { return }
        imageLoader.loadImage(from: url)
            .observe(on: MainScheduler.instance)
            .subscribe(with: self, onSuccess: { owner, image in
                owner.avatarView.image = image
            })
            .disposed(by: avatarDisposeBag)
    }

    private func bind(_ control: UIControl, action: FriendProfileViewModel.Action) {
        control.rx.controlEvent(.touchUpInside)
            .map { action }
            .bind(to: actionRelay)
            .disposed(by: disposeBag)
    }

    private static func makeLabel(
        size: CGFloat,
        weight: UIFont.Weight,
        color: UIColor = AppTheme.primaryText
    ) -> UILabel {
        let label = UILabel()
        label.textColor = color
        label.font = AppTheme.roundedFont(size: size, weight: weight)
        return label
    }

    private static func makeDivider() -> UIView {
        let view = UIView()
        view.backgroundColor = AppTheme.fieldBorder.withAlphaComponent(0.65)
        view.snp.makeConstraints { $0.height.equalTo(1) }
        return view
    }
}

private final class BlockedProfileNoticeView: UIView {
    init() {
        super.init(frame: .zero)
        backgroundColor = AppTheme.fieldBackground
        layer.cornerRadius = 18

        let icon = UIImageView(
            image: UIImage(named: "friend_profile_blocked")?
                .withRenderingMode(.alwaysOriginal)
        )
        icon.contentMode = .scaleAspectFit
        icon.snp.makeConstraints { $0.width.height.equalTo(24) }

        let label = UILabel()
        label.text = "Esta persona está bloqueada. La comunicación está desactivada."
        label.textColor = AppTheme.secondaryText.withAlphaComponent(0.34)
        label.font = AppTheme.roundedFont(size: 17, weight: .regular)
        label.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [icon, label])
        stack.axis = .horizontal
        stack.alignment = .top
        stack.spacing = 14
        addSubview(stack)
        stack.snp.makeConstraints { $0.edges.equalToSuperview().inset(20) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }
}

private final class FriendBadgeView: UIView {
    init() {
        super.init(frame: .zero)
        backgroundColor = UIColor(red: 0.25, green: 0.17, blue: 0.22, alpha: 1)
        layer.borderWidth = 1
        layer.borderColor = UIColor(red: 0.42, green: 0.23, blue: 0.34, alpha: 1).cgColor
        layer.cornerRadius = 20
        let icon = UIImageView(
            image: UIImage(named: "friend_profile_check")?.withRenderingMode(.alwaysOriginal)
        )
        icon.contentMode = .scaleAspectFit
        let label = UILabel()
        label.text = "Amistades"
        label.textColor = AppTheme.accent
        label.font = AppTheme.roundedFont(size: 15, weight: .regular)
        let stack = UIStackView(arrangedSubviews: [icon, label])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 8
        addSubview(stack)
        stack.snp.makeConstraints { $0.edges.equalToSuperview().inset(12) }
        icon.snp.makeConstraints { $0.width.height.equalTo(18) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }
}

private final class FriendProfileActionRow: UIControl {
    private let titleLabel = UILabel()

    init(assetName: String, title: String, subtitle: String?) {
        super.init(frame: .zero)
        let icon = UIImageView(
            image: UIImage(named: assetName)?.withRenderingMode(.alwaysOriginal)
        )
        icon.contentMode = .scaleAspectFit
        icon.snp.makeConstraints { $0.width.height.equalTo(26) }
        titleLabel.text = title
        titleLabel.textColor = AppTheme.primaryText
        titleLabel.font = AppTheme.roundedFont(size: 18, weight: .semibold)
        let labels = UIStackView(arrangedSubviews: [titleLabel])
        labels.axis = .vertical
        labels.alignment = .leading
        labels.spacing = 6
        if let subtitle {
            let subtitleLabel = UILabel()
            subtitleLabel.text = subtitle
            subtitleLabel.textColor = AppTheme.secondaryText
            subtitleLabel.font = AppTheme.roundedFont(size: 14, weight: .regular)
            subtitleLabel.numberOfLines = 0
            labels.addArrangedSubview(subtitleLabel)
        }
        let disclosure = UIImageView(
            image: UIImage(named: "profile_disclosure")?.withRenderingMode(.alwaysOriginal)
        )
        disclosure.contentMode = .scaleAspectFit
        disclosure.snp.makeConstraints { $0.width.height.equalTo(20) }
        let stack = UIStackView(arrangedSubviews: [icon, labels, UIView(), disclosure])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 14
        stack.isUserInteractionEnabled = false
        addSubview(stack)
        stack.snp.makeConstraints { $0.edges.equalToSuperview().inset(16) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }

    func update(title: String) { titleLabel.text = title }
}

private final class FriendProfileActionButton: UIControl {
    enum Style { case gradient, outline, accentOutline }
    enum IconPlacement { case leading, trailing }

    private let gradientLayer = CAGradientLayer()
    private let titleLabel = UILabel()
    private let style: Style

    init(
        title: String,
        style: Style,
        assetName: String,
        iconPlacement: IconPlacement = .leading
    ) {
        self.style = style
        super.init(frame: .zero)
        clipsToBounds = true
        titleLabel.text = title
        titleLabel.textColor = style == .accentOutline ? AppTheme.accent : .white
        titleLabel.font = AppTheme.roundedFont(size: 17, weight: .bold)
        let icon = UIImageView(
            image: UIImage(named: assetName)?.withRenderingMode(.alwaysOriginal)
        )
        icon.contentMode = .scaleAspectFit
        icon.snp.makeConstraints { $0.width.height.equalTo(24) }
        let arrangedSubviews: [UIView]
        switch iconPlacement {
        case .leading:
            arrangedSubviews = [icon, titleLabel]
        case .trailing:
            arrangedSubviews = [titleLabel, icon]
        }
        let stack = UIStackView(arrangedSubviews: arrangedSubviews)
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 10
        stack.isUserInteractionEnabled = false
        addSubview(stack)
        stack.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.leading.greaterThanOrEqualToSuperview().inset(12)
            make.trailing.lessThanOrEqualToSuperview().inset(12)
        }
        switch style {
        case .gradient:
            gradientLayer.colors = [AppTheme.gradientStart.cgColor, AppTheme.gradientEnd.cgColor]
            gradientLayer.startPoint = CGPoint(x: 0, y: 0.5)
            gradientLayer.endPoint = CGPoint(x: 1, y: 0.5)
            layer.insertSublayer(gradientLayer, at: 0)
        case .outline:
            backgroundColor = AppTheme.fieldBackground
            layer.borderWidth = 1
            layer.borderColor = AppTheme.fieldBorder.cgColor
        case .accentOutline:
            backgroundColor = UIColor(red: 0.24, green: 0.16, blue: 0.21, alpha: 1)
            layer.borderWidth = 1
            layer.borderColor = UIColor(red: 0.42, green: 0.23, blue: 0.34, alpha: 1).cgColor
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradientLayer.frame = bounds
        layer.cornerRadius = bounds.height / 2
    }

    override var isEnabled: Bool {
        didSet { alpha = isEnabled ? 1 : 0.5 }
    }

    func updateTitle(_ title: String) {
        titleLabel.text = title
        accessibilityLabel = title
    }
}

private final class FriendProfileInterestFlowView: UIView {
    private let imageLoader: RemoteImageLoading
    private var pills: [UIView] = []
    private var measuredHeight: CGFloat = 0

    init(imageLoader: RemoteImageLoading) {
        self.imageLoader = imageLoader
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: measuredHeight)
    }

    func update(_ interests: [FriendProfileInterest]) {
        pills.forEach { $0.removeFromSuperview() }
        pills = interests.map { interest in
            let pill = FriendProfileInterestPillView(imageLoader: imageLoader)
            pill.translatesAutoresizingMaskIntoConstraints = false
            pill.update(interest)
            addSubview(pill)
            return pill
        }
        setNeedsLayout()
        invalidateIntrinsicContentSize()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let horizontalSpacing: CGFloat = 8
        let verticalSpacing: CGFloat = 10
        var origin = CGPoint.zero
        var rowHeight: CGFloat = 0
        for pill in pills {
            let size = pill.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
            if origin.x > 0, origin.x + size.width > bounds.width {
                origin.x = 0
                origin.y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            pill.frame = CGRect(origin: origin, size: size)
            origin.x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
        let height = pills.isEmpty ? 0 : origin.y + rowHeight
        if abs(height - measuredHeight) > 0.5 {
            measuredHeight = height
            invalidateIntrinsicContentSize()
        }
    }
}

private final class FriendProfileInterestPillView: UIView {
    private let imageLoader: RemoteImageLoading
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private var disposeBag = DisposeBag()

    init(imageLoader: RemoteImageLoading) {
        self.imageLoader = imageLoader
        super.init(frame: .zero)
        layer.borderWidth = 1
        layer.borderColor = AppTheme.fieldBorder.cgColor
        layer.cornerRadius = 22
        iconView.contentMode = .scaleAspectFit
        titleLabel.textColor = AppTheme.primaryText
        titleLabel.font = AppTheme.roundedFont(size: 16, weight: .regular)
        let stack = UIStackView(arrangedSubviews: [iconView, titleLabel])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 9
        addSubview(stack)
        stack.snp.makeConstraints { $0.edges.equalToSuperview().inset(12) }
        iconView.snp.makeConstraints { $0.width.height.equalTo(20) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }

    func update(_ interest: FriendProfileInterest) {
        titleLabel.text = interest.name
        iconView.isHidden = interest.iconUrl == nil
        disposeBag = DisposeBag()
        iconView.image = nil
        guard let url = interest.iconUrl else { return }
        imageLoader.loadImage(from: url)
            .observe(on: MainScheduler.instance)
            .subscribe(with: self, onSuccess: { owner, image in
                owner.iconView.image = image.withRenderingMode(.alwaysOriginal)
            })
            .disposed(by: disposeBag)
    }
}
