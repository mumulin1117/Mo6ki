import RxCocoa
import RxSwift
import SnapKit
import UIKit

protocol ProfileCoordinating: AnyObject {
    func handleProfileRoute(_ route: ProfileRoute)
}

final class ProfileViewController: BaseViewController<ProfileViewModel> {
    private let imageLoader: RemoteImageLoading
    private weak var coordinator: ProfileCoordinating?
    private let loadRelay = PublishRelay<Void>()
    private let actionRelay = PublishRelay<ProfileViewModel.Action>()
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
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = "Tu espacio."
        label.textColor = AppTheme.primaryText
        label.font = UIFont(name: "Georgia-Bold", size: 30)
            ?? AppTheme.roundedFont(size: 30, weight: .bold)
        return label
    }()
    private let settingsButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(
            UIImage(named: "profile_settings")?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        button.accessibilityLabel = "Configuración"
        return button
    }()
    private let avatarView: UIImageView = {
        let view = UIImageView()
        view.backgroundColor = UIColor(red: 0.24, green: 0.28, blue: 0.32, alpha: 1)
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.layer.cornerRadius = 46
        return view
    }()
    private let nameLabel = ProfileViewController.makeLabel(
        size: 26,
        weight: .bold,
        alignment: .center
    )
    private let cityLabel = ProfileViewController.makeLabel(
        size: 17,
        weight: .regular,
        color: AppTheme.secondaryText,
        alignment: .center
    )
    private let bioLabel = ProfileViewController.makeLabel(
        size: 16,
        weight: .regular,
        color: UIColor(red: 0.78, green: 0.76, blue: 0.79, alpha: 1),
        alignment: .center
    )
    private let editProfileButton: UIButton = {
        var configuration = UIButton.Configuration.plain()
        configuration.title = "Editar perfil"
        configuration.baseForegroundColor = AppTheme.primaryText
        configuration.contentInsets = NSDirectionalEdgeInsets(
            top: 11,
            leading: 22,
            bottom: 11,
            trailing: 22
        )
        let button = UIButton(configuration: configuration)
        button.titleLabel?.font = AppTheme.roundedFont(size: 17, weight: .regular)
        button.layer.cornerRadius = 23
        button.layer.borderWidth = 1
        button.layer.borderColor = UIColor(red: 0.35, green: 0.34, blue: 0.37, alpha: 1).cgColor
        return button
    }()
    private let interestsTitleLabel: UILabel = {
        let label = UILabel()
        label.text = "Intereses"
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 18, weight: .bold)
        return label
    }()
    private let interestsView: ProfileInterestFlowView
    private let interestsSection: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 14
        stack.isHidden = true
        return stack
    }()
    private let rowsStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        return stack
    }()
    private let dinnersRow = ProfileMenuRow(
        assetName: "profile_calendar",
        fallbackSymbolName: nil,
        title: "Mis cenas",
        subtitle: nil
    )
    private let coinsRow = ProfileMenuRow(
        assetName: "gift_coin",
        fallbackSymbolName: nil,
        title: "Mis monedas",
        subtitle: "0 monedas · Para regalos especiales"
    )
    private let preferencesRow = ProfileMenuRow(
        assetName: "discover_filter",
        fallbackSymbolName: nil,
        title: "Preferencias para cenar",
        subtitle: nil
    )
    private let safetyRow = ProfileMenuRow(
        assetName: "plan_help",
        fallbackSymbolName: nil,
        title: "Seguridad y ayuda",
        subtitle: nil
    )
    private let aboutRow = ProfileMenuRow(
        assetName: "icebreaker_question",
        fallbackSymbolName: nil,
        title: "Acerca de Mo6ki",
        subtitle: "Cómo Mo6ki conecta a las personas"
    )
    private let loadingIndicator: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .large)
        view.color = AppTheme.primaryText
        view.hidesWhenStopped = true
        return view
    }()

    init(
        viewModel: ProfileViewModel,
        imageLoader: RemoteImageLoading,
        coordinator: ProfileCoordinating
    ) {
        self.imageLoader = imageLoader
        self.coordinator = coordinator
        interestsView = ProfileInterestFlowView(imageLoader: imageLoader)
        super.init(viewModel: viewModel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func configureAppearance() {
        super.configureAppearance()
        view.backgroundColor = AppTheme.background
        navigationItem.largeTitleDisplayMode = .never

        let titleItem = UIBarButtonItem(customView: titleLabel)
        let settingsItem = UIBarButtonItem(customView: settingsButton)
        settingsButton.snp.makeConstraints { make in
            make.width.height.equalTo(44)
        }
        if #available(iOS 26.0, *) {
            titleItem.hidesSharedBackground = true
            navigationItem.leadingItemGroups = [titleItem.creatingFixedGroup()]
            navigationItem.trailingItemGroups = [settingsItem.creatingFixedGroup()]
        } else {
            navigationItem.leftBarButtonItem = titleItem
            navigationItem.rightBarButtonItem = settingsItem
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        loadRelay.accept(())
    }

    override func buildViewHierarchy() {
        super.buildViewHierarchy()
        view.addSubview(scrollView)
        scrollView.addSubview(contentStack)
        view.addSubview(loadingIndicator)

        let profileStack = UIStackView(arrangedSubviews: [
            avatarView,
            nameLabel,
            cityLabel,
            bioLabel,
            editProfileButton
        ])
        profileStack.axis = .vertical
        profileStack.alignment = .center
        profileStack.spacing = 0
        profileStack.setCustomSpacing(14, after: avatarView)
        profileStack.setCustomSpacing(6, after: nameLabel)
        profileStack.setCustomSpacing(12, after: cityLabel)
        profileStack.setCustomSpacing(20, after: bioLabel)

        [dinnersRow, coinsRow, preferencesRow, safetyRow, aboutRow]
            .enumerated()
            .forEach { index, row in
                rowsStack.addArrangedSubview(row)
                if index < 4 {
                    rowsStack.addArrangedSubview(Self.makeDivider())
                }
            }

        interestsSection.addArrangedSubview(interestsTitleLabel)
        interestsSection.addArrangedSubview(interestsView)
        [profileStack, interestsSection, rowsStack].forEach(contentStack.addArrangedSubview)
        contentStack.setCustomSpacing(38, after: profileStack)
        contentStack.setCustomSpacing(30, after: interestsSection)

        settingsButton.rx.tap
            .map { ProfileViewModel.Action.settings }
            .bind(to: actionRelay)
            .disposed(by: disposeBag)
        editProfileButton.rx.tap
            .map { ProfileViewModel.Action.editProfile }
            .bind(to: actionRelay)
            .disposed(by: disposeBag)
        bind(dinnersRow, action: .myDinners)
        bind(coinsRow, action: .coins)
        bind(preferencesRow, action: .dinnerPreferences)
        bind(safetyRow, action: .safetyAndSupport)
        bind(aboutRow, action: .aboutMo6ki)
    }

    override func makeConstraints() {
        super.makeConstraints()
        scrollView.snp.makeConstraints { make in
            make.edges.equalTo(view.safeAreaLayoutGuide)
        }
        contentStack.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide).inset(
                UIEdgeInsets(top: 34, left: 24, bottom: 30, right: 24)
            )
            make.width.equalTo(scrollView.frameLayoutGuide).inset(24)
        }
        avatarView.snp.makeConstraints { make in
            make.width.height.equalTo(92)
        }
        editProfileButton.snp.makeConstraints { make in
            make.height.greaterThanOrEqualTo(46)
        }
        loadingIndicator.snp.makeConstraints { make in
            make.center.equalTo(view.safeAreaLayoutGuide)
        }
    }

    override func bindViewModel() {
        super.bindViewModel()
        let output = viewModel.transform(input: .init(
            load: loadRelay.asObservable(),
            actionTapped: actionRelay.asObservable()
        ))
        output.content
            .compactMap { $0 }
            .drive(with: self) { owner, content in
                owner.apply(content)
            }
            .disposed(by: disposeBag)
        output.isLoading
            .drive(with: self) { owner, isLoading in
                isLoading
                    ? owner.loadingIndicator.startAnimating()
                    : owner.loadingIndicator.stopAnimating()
            }
            .disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in
                owner.showError(title: "No se pudo cargar tu perfil", message: message)
            }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                owner.coordinator?.handleProfileRoute(route)
            }
            .disposed(by: disposeBag)
    }

    private func apply(_ content: ProfileContent) {
        nameLabel.text = content.name
        cityLabel.text = content.cityName
        cityLabel.isHidden = content.cityName?.isEmpty != false
        bioLabel.text = content.bio
        bioLabel.isHidden = content.bio?.isEmpty != false
        interestsSection.isHidden = content.interests.isEmpty
        interestsView.update(content.interests)
        coinsRow.updateSubtitle("\(content.balanceCoins) monedas · Para regalos especiales")
        loadAvatar(from: content.avatarURL)
    }

    private func loadAvatar(from url: URL?) {
        avatarDisposeBag = DisposeBag()
        avatarView.image = nil
        guard let url else { return }
        imageLoader.loadImage(from: url)
            .observe(on: MainScheduler.instance)
            .subscribe(with: avatarView, onSuccess: { imageView, image in
                imageView.image = image
            })
            .disposed(by: avatarDisposeBag)
    }

    private func bind(_ control: UIControl, action: ProfileViewModel.Action) {
        control.rx.controlEvent(.touchUpInside)
            .map { action }
            .bind(to: actionRelay)
            .disposed(by: disposeBag)
    }

    private static func makeLabel(
        size: CGFloat,
        weight: UIFont.Weight,
        color: UIColor = AppTheme.primaryText,
        alignment: NSTextAlignment
    ) -> UILabel {
        let label = UILabel()
        label.textColor = color
        label.font = AppTheme.roundedFont(size: size, weight: weight)
        label.textAlignment = alignment
        label.numberOfLines = 0
        return label
    }

    private static func makeDivider() -> UIView {
        let view = UIView()
        view.backgroundColor = UIColor(white: 0.27, alpha: 1)
        view.snp.makeConstraints { make in
            make.height.equalTo(1 / UIScreen.main.scale)
        }
        return view
    }
}

private final class ProfileMenuRow: UIControl {
    private let iconView: UIImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        return view
    }()
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 18, weight: .medium)
        label.numberOfLines = 0
        return label
    }()
    private let subtitleLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 14, weight: .regular)
        label.numberOfLines = 0
        return label
    }()
    private let disclosureView: UIImageView = {
        let view = UIImageView(
            image: UIImage(named: "profile_disclosure")?.withRenderingMode(.alwaysOriginal)
        )
        view.contentMode = .scaleAspectFit
        return view
    }()

    init(
        assetName: String?,
        fallbackSymbolName: String?,
        title: String,
        subtitle: String?
    ) {
        super.init(frame: .zero)
        titleLabel.text = title
        updateSubtitle(subtitle)
        if let assetName, let image = UIImage(named: assetName) {
            iconView.image = image.withRenderingMode(.alwaysOriginal)
        } else if let fallbackSymbolName {
            iconView.image = UIImage(systemName: fallbackSymbolName)?
                .withRenderingMode(.alwaysTemplate)
            iconView.tintColor = UIColor(red: 0.88, green: 0.86, blue: 0.90, alpha: 1)
        } else {
            iconView.backgroundColor = AppTheme.fieldBackground
            iconView.layer.cornerRadius = 7
        }
        accessibilityTraits = .button
        accessibilityLabel = title
        buildHierarchy()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.58 : 1 }
    }

    func updateSubtitle(_ subtitle: String?) {
        subtitleLabel.text = subtitle
        subtitleLabel.isHidden = subtitle?.isEmpty != false
        accessibilityValue = subtitle
    }

    private func buildHierarchy() {
        let labels = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        labels.axis = .vertical
        labels.alignment = .fill
        labels.spacing = 5
        [iconView, labels, disclosureView].forEach {
            $0.isUserInteractionEnabled = false
        }
        addSubview(iconView)
        addSubview(labels)
        addSubview(disclosureView)
        iconView.snp.makeConstraints { make in
            make.leading.equalToSuperview()
            make.centerY.equalToSuperview()
            make.width.height.equalTo(30)
        }
        labels.snp.makeConstraints { make in
            make.top.greaterThanOrEqualToSuperview().offset(20)
            make.bottom.lessThanOrEqualToSuperview().inset(20)
            make.leading.equalTo(iconView.snp.trailing).offset(16)
            make.centerY.equalToSuperview()
        }
        disclosureView.snp.makeConstraints { make in
            make.leading.greaterThanOrEqualTo(labels.snp.trailing).offset(14)
            make.trailing.equalToSuperview()
            make.centerY.equalToSuperview()
            make.width.equalTo(10)
            make.height.equalTo(18)
        }
        snp.makeConstraints { make in
            make.height.greaterThanOrEqualTo(76)
        }
    }
}

private final class ProfileInterestFlowView: UIView {
    private let imageLoader: RemoteImageLoading
    private var pills: [ProfileInterestPill] = []
    private var measuredHeight: CGFloat = 0

    init(imageLoader: RemoteImageLoading) {
        self.imageLoader = imageLoader
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: measuredHeight)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let availableWidth = bounds.width
        guard availableWidth > 0 else { return }
        let horizontalSpacing: CGFloat = 8
        let verticalSpacing: CGFloat = 8
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for pill in pills {
            let preferred = pill.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
            let width = min(preferred.width, availableWidth)
            if x > 0, x + width > availableWidth {
                x = 0
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            pill.frame = CGRect(x: x, y: y, width: width, height: preferred.height)
            x += width + horizontalSpacing
            rowHeight = max(rowHeight, preferred.height)
        }
        let newHeight = pills.isEmpty ? 0 : y + rowHeight
        guard abs(measuredHeight - newHeight) > 0.5 else { return }
        measuredHeight = newHeight
        invalidateIntrinsicContentSize()
    }

    func update(_ interests: [AuthenticatedUserInterest]) {
        pills.forEach { $0.removeFromSuperview() }
        pills = interests.map { interest in
            let pill = ProfileInterestPill(imageLoader: imageLoader)
            pill.update(interest)
            addSubview(pill)
            return pill
        }
        measuredHeight = 0
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }
}

private final class ProfileInterestPill: UIView {
    private let imageLoader: RemoteImageLoading
    private let iconView: UIImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        return view
    }()
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 16, weight: .regular)
        return label
    }()
    private var imageDisposeBag = DisposeBag()

    init(imageLoader: RemoteImageLoading) {
        self.imageLoader = imageLoader
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        layer.cornerRadius = 19
        layer.borderWidth = 1
        layer.borderColor = UIColor(red: 0.36, green: 0.35, blue: 0.38, alpha: 1).cgColor
        let stack = UIStackView(arrangedSubviews: [iconView, titleLabel])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 8
        addSubview(stack)
        stack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(
                UIEdgeInsets(top: 9, left: 13, bottom: 9, right: 15)
            )
        }
        iconView.snp.makeConstraints { make in
            make.width.height.equalTo(20)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    func update(_ interest: AuthenticatedUserInterest) {
        titleLabel.text = interest.name
        iconView.image = nil
        iconView.backgroundColor = UIColor(red: 0.96, green: 0.65, blue: 0.78, alpha: 1)
        iconView.layer.cornerRadius = 4
        imageDisposeBag = DisposeBag()
        guard let iconURL = interest.iconUrl.flatMap(URL.init(string:)) else { return }
        imageLoader.loadImage(from: iconURL)
            .observe(on: MainScheduler.instance)
            .subscribe(with: iconView, onSuccess: { imageView, image in
                imageView.backgroundColor = .clear
                imageView.image = image.withRenderingMode(.alwaysOriginal)
            })
            .disposed(by: imageDisposeBag)
    }
}
