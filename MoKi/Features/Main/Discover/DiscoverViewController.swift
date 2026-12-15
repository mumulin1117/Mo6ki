import UIKit
import SnapKit
import RxCocoa
import RxSwift

protocol DiscoverCoordinating: AnyObject {
    func showCreatePlan()
    func showMyDinners()
    func showPlanDetails(id: UUID)
    func showLocationPicker(
        locations: [DiscoverLocation],
        selectedLocation: DiscoverLocation?,
        onSelect: @escaping (DiscoverLocation) -> Void
    )
    func showFilter(
        initialFilter: DiscoverFilter,
        locations: [DiscoverLocation],
        onApply: @escaping (DiscoverFilter) -> Void
    )
}

final class DiscoverViewController: BaseViewController<DiscoverViewModel> {
    private weak var coordinator: DiscoverCoordinating?
    private let brandLabel: UILabel = {
        let label = UILabel()
        label.text = "Mo6ki"
        label.textColor = AppTheme.primaryText
        label.font = UIFont(name: "Georgia-Bold", size: 30)
            ?? .systemFont(ofSize: 30, weight: .bold)
        return label
    }()

    private let locationControl = DiscoverLocationControl()

    private let filterButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(
            DiscoverViewController.filterIcon(named: "discover_filter"),
            for: .normal
        )
        button.accessibilityLabel = "Filtrar cenas"
        return button
    }()

    private let discoverLabel: UILabel = {
        let label = UILabel()
        label.text = "Descubrir"
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 17, weight: .medium)
        return label
    }()

    private let myDinnersButton = DiscoverMyDinnersControl()

    private let separatorView: UIView = {
        let view = UIView()
        view.backgroundColor = AppTheme.fieldBorder.withAlphaComponent(0.7)
        return view
    }()

    private let cardContainer = UIView()
    private var frontDinnerCard: DiscoverDinnerCardView
    private var backDinnerCard: DiscoverDinnerCardView
    private let cardPanGesture = UIPanGestureRecognizer()
    private let dismissPlanAction: PublishRelay<Void>
    private let createPlanAction: PublishRelay<Void>
    private let clearFiltersAction: PublishRelay<Void>
    private let planTappedAction = PublishRelay<Void>()
    private let locationSelectedAction = PublishRelay<DiscoverLocation>()
    private let filterAppliedAction = PublishRelay<DiscoverFilter>()
    private let defaultEmptyStateView: AppEmptyStateView
    private let filteredEmptyStateView: AppEmptyStateView
    private var isCardTransitioning = false

    private let actionStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .fill
        stack.spacing = 12
        return stack
    }()

    private let loadingIndicator: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .medium)
        view.color = AppTheme.primaryText
        view.hidesWhenStopped = true
        return view
    }()

    private let dismissButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setBackgroundImage(
            UIImage(named: "close_circle_icon")?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        button.accessibilityLabel = "Descartar cena"
        return button
    }()

    private let joinButton = GradientButton(
        title: "Unirme a la cena",
        icon: UIImage(named: "right_arrow_icon")?.withRenderingMode(.alwaysOriginal),
        iconPlacement: .trailing
    )

    init(
        viewModel: DiscoverViewModel,
        imageLoader: RemoteImageLoading,
        coordinator: DiscoverCoordinating
    ) {
        let dismissPlanAction = PublishRelay<Void>()
        let createPlanAction = PublishRelay<Void>()
        let clearFiltersAction = PublishRelay<Void>()
        self.dismissPlanAction = dismissPlanAction
        self.createPlanAction = createPlanAction
        self.clearFiltersAction = clearFiltersAction
        self.coordinator = coordinator
        defaultEmptyStateView = AppEmptyStateView(kind: .discoverPlans) {
            createPlanAction.accept(())
        }
        filteredEmptyStateView = AppEmptyStateView(kind: .filteredDiscoverPlans) {
            clearFiltersAction.accept(())
        }
        defaultEmptyStateView.isHidden = true
        filteredEmptyStateView.isHidden = true
        frontDinnerCard = DiscoverDinnerCardView(imageLoader: imageLoader)
        backDinnerCard = DiscoverDinnerCardView(imageLoader: imageLoader)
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

        let brandItem = UIBarButtonItem(customView: brandLabel)
        let locationItem = UIBarButtonItem(customView: locationControl)
        let filterItem = UIBarButtonItem(customView: filterButton)
        filterButton.snp.makeConstraints { make in
            make.width.equalTo(44)
        }

        if #available(iOS 26.0, *) {
            brandItem.hidesSharedBackground = true
            navigationItem.leadingItemGroups = [brandItem.creatingFixedGroup()]
            navigationItem.trailingItemGroups = [
                locationItem.creatingFixedGroup(),
                .fixedSpace(),
                filterItem.creatingFixedGroup()
            ]
        } else {
            navigationItem.leftBarButtonItem = brandItem
            navigationItem.rightBarButtonItems = [filterItem, locationItem]
        }
    }

    override func buildViewHierarchy() {
        super.buildViewHierarchy()

        let sectionHeader = UIStackView(arrangedSubviews: [discoverLabel, myDinnersButton])
        sectionHeader.axis = .horizontal
        sectionHeader.alignment = .center
        sectionHeader.distribution = .equalSpacing

        actionStack.addArrangedSubview(dismissButton)
        actionStack.addArrangedSubview(joinButton)
        cardContainer.addSubview(backDinnerCard)
        cardContainer.addSubview(frontDinnerCard)
        cardPanGesture.addTarget(self, action: #selector(handleCardPan(_:)))
        cardPanGesture.delegate = self
        cardContainer.addGestureRecognizer(cardPanGesture)
        let cardTapGesture = UITapGestureRecognizer()
        cardTapGesture.require(toFail: cardPanGesture)
        cardContainer.addGestureRecognizer(cardTapGesture)
        cardTapGesture.rx.event
            .map { _ in () }
            .bind(to: planTappedAction)
            .disposed(by: disposeBag)

        [
            sectionHeader,
            separatorView,
            cardContainer,
            actionStack,
            defaultEmptyStateView,
            filteredEmptyStateView,
            loadingIndicator
        ].forEach(view.addSubview)

        sectionHeader.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(12)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
        }
        separatorView.snp.makeConstraints { make in
            make.top.equalTo(sectionHeader.snp.bottom).offset(14)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
            make.height.equalTo(1)
        }
        actionStack.snp.makeConstraints { make in
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
            make.bottom.equalTo(view.safeAreaLayoutGuide).inset(16)
        }
        dismissButton.snp.makeConstraints { make in
            make.width.height.equalTo(56)
        }
        cardContainer.snp.makeConstraints { make in
            make.top.equalTo(separatorView.snp.bottom).offset(10)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
            make.bottom.equalTo(actionStack.snp.top).offset(-20)
        }
        [backDinnerCard, frontDinnerCard].forEach { card in
            card.snp.makeConstraints { make in
                make.edges.equalToSuperview()
            }
        }
        prepareAsBackCard(backDinnerCard)
        [defaultEmptyStateView, filteredEmptyStateView].forEach { emptyStateView in
            emptyStateView.snp.makeConstraints { make in
                make.centerY.equalTo(cardContainer)
                make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(32)
            }
        }
        loadingIndicator.snp.makeConstraints { make in
            make.center.equalTo(cardContainer)
        }
    }

    override func bindViewModel() {
        super.bindViewModel()
        dismissButton.rx.tap
            .bind(with: self) { owner, _ in
                owner.animateDismissedCard()
            }
            .disposed(by: disposeBag)
        joinButton.rx.tap
            .bind(to: planTappedAction)
            .disposed(by: disposeBag)

        let output = viewModel.transform(
            input: .init(
                load: .just(()),
                dismissTapped: dismissPlanAction.asObservable(),
                createPlanTapped: createPlanAction.asObservable(),
                myDinnersTapped: myDinnersButton.rx.controlEvent(.touchUpInside).asObservable(),
                locationTapped: locationControl.rx.controlEvent(.touchUpInside).asObservable(),
                locationSelected: locationSelectedAction.asObservable(),
                filterTapped: filterButton.rx.tap.asObservable(),
                filterApplied: filterAppliedAction.asObservable(),
                clearFiltersTapped: clearFiltersAction.asObservable(),
                planTapped: planTappedAction.asObservable()
            )
        )
        output.selectedCity
            .compactMap { $0 }
            .drive(with: self) { owner, city in
                owner.locationControl.update(city: city)
            }
            .disposed(by: disposeBag)
        output.cards
            .drive(with: self) { owner, cards in
                guard let cards else { return }
                owner.frontDinnerCard.update(content: cards.current)
                owner.backDinnerCard.update(content: cards.next)
            }
            .disposed(by: disposeBag)
        output.isLoading
            .drive(with: self) { owner, isLoading in
                isLoading
                    ? owner.loadingIndicator.startAnimating()
                    : owner.loadingIndicator.stopAnimating()
            }
            .disposed(by: disposeBag)
        output.emptyState
            .drive(with: self) { owner, state in
                let showsDefaultEmptyState = state == .noPlans
                let showsFilteredEmptyState = state == .noFilterMatches
                let hidesPlanContent = showsDefaultEmptyState
                    || showsFilteredEmptyState
                    || state == .unavailable
                owner.defaultEmptyStateView.isHidden = !showsDefaultEmptyState
                owner.filteredEmptyStateView.isHidden = !showsFilteredEmptyState
                owner.cardContainer.isHidden = hidesPlanContent
                owner.actionStack.isHidden = hidesPlanContent
            }
            .disposed(by: disposeBag)
        output.hasActiveFilter
            .drive(with: self) { owner, hasActiveFilter in
                let imageName = hasActiveFilter
                    ? "discover_filter_active"
                    : "discover_filter"
                owner.filterButton.setImage(
                    Self.filterIcon(named: imageName),
                    for: .normal
                )
                owner.filterButton.accessibilityValue = hasActiveFilter
                    ? "Filtros aplicados"
                    : nil
            }
            .disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in
                owner.showError(title: "No se pudieron cargar las cenas", message: message)
            }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                switch route {
                case .createPlan:
                    owner.coordinator?.showCreatePlan()
                case .myDinners:
                    owner.coordinator?.showMyDinners()
                case let .planDetails(id):
                    owner.coordinator?.showPlanDetails(id: id)
                case let .selectLocation(locations, selectedLocation):
                    owner.coordinator?.showLocationPicker(
                        locations: locations,
                        selectedLocation: selectedLocation,
                        onSelect: { [weak owner] location in
                            guard let owner = owner else { return }
                            owner.locationSelectedAction.accept(location)
                        }
                    )
                case let .filter(initialFilter, locations):
                    owner.coordinator?.showFilter(
                        initialFilter: initialFilter,
                        locations: locations,
                        onApply: { [weak owner] filter in
                            guard let owner = owner else { return }
                            owner.filterAppliedAction.accept(filter)
                        }
                    )
                }
            }
            .disposed(by: disposeBag)
    }

    private static func filterIcon(named imageName: String) -> UIImage? {
        guard let image = UIImage(named: imageName) else { return nil }
        let iconSize = CGSize(width: 24, height: 24)
        let renderer = UIGraphicsImageRenderer(size: iconSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: iconSize))
        }
        .withRenderingMode(.alwaysOriginal)
    }

    private func animateDismissedCard() {
        guard !isCardTransitioning, !cardContainer.isHidden else { return }

        view.layoutIfNeeded()
        isCardTransitioning = true
        dismissButton.isEnabled = false
        joinButton.isEnabled = false

        let card = frontDinnerCard
        let revealedCard = backDinnerCard
        let dismissButton = dismissButton
        let joinButton = joinButton
        let distance = max(view.bounds.width, card.bounds.width) * 1.1

        UIView.animateKeyframes(
            withDuration: 0.46,
            delay: 0,
            options: [.calculationModeCubic, .beginFromCurrentState],
            animations: {
                UIView.addKeyframe(
                    withRelativeStartTime: 0,
                    relativeDuration: 0.18
                ) {
                    card.transform = CGAffineTransform(
                        translationX: 16,
                        y: -10
                    )
                    .rotated(by: 0.05)
                    .scaledBy(x: 1.02, y: 1.02)
                }
                UIView.addKeyframe(
                    withRelativeStartTime: 0.16,
                    relativeDuration: 0.84
                ) {
                    card.alpha = 0
                    card.transform = CGAffineTransform(
                        translationX: -distance,
                        y: -distance * 0.32
                    )
                    .rotated(by: -0.32)
                    .scaledBy(x: 0.86, y: 0.86)
                }
                UIView.addKeyframe(
                    withRelativeStartTime: 0.08,
                    relativeDuration: 0.82
                ) {
                    revealedCard.alpha = 1
                    revealedCard.transform = .identity
                }
            },
            completion: { [weak self] finished in
                guard let self = self else { return }
                guard finished else {
                    card.alpha = 1
                    card.transform = .identity
                    self.prepareAsBackCard(revealedCard)
                    dismissButton.isEnabled = true
                    joinButton.isEnabled = true
                    self.isCardTransitioning = false
                    return
                }

                self.frontDinnerCard = revealedCard
                self.backDinnerCard = card
                self.cardContainer.insertSubview(card, belowSubview: revealedCard)
                self.prepareAsBackCard(card)
                self.dismissPlanAction.accept(())
                self.finishCardTransition()
            }
        )
    }

    @objc
    private func handleCardPan(_ gesture: UIPanGestureRecognizer) {
        let translation = gesture.translation(in: cardContainer)
        switch gesture.state {
        case .began:
            isCardTransitioning = true
            dismissButton.isEnabled = false
            joinButton.isEnabled = false
        case .changed:
            updateCards(for: translation)
        case .ended:
            let velocity = gesture.velocity(in: cardContainer)
            let distanceThreshold = frontDinnerCard.bounds.width * 0.28
            let shouldDismiss = abs(translation.x) >= distanceThreshold
                || abs(velocity.x) >= 700
            if shouldDismiss {
                let direction: CGFloat = (abs(velocity.x) >= 120)
                    ? (velocity.x < 0 ? -1 : 1)
                    : (translation.x < 0 ? -1 : 1)
                completePanDismissal(direction: direction, translation: translation)
            } else {
                restoreDraggedCards()
            }
        case .cancelled, .failed:
            restoreDraggedCards()
        default:
            break
        }
    }

    private func updateCards(for translation: CGPoint) {
        let cardWidth = max(frontDinnerCard.bounds.width, 1)
        let progress = min(abs(translation.x) / (cardWidth * 0.5), 1)
        let rotation = (translation.x / cardWidth) * 0.22

        frontDinnerCard.transform = CGAffineTransform(
            translationX: translation.x,
            y: translation.y * 0.32
        )
        .rotated(by: rotation)
        frontDinnerCard.alpha = 1 - progress * 0.18

        let backScale = 0.96 + 0.04 * progress
        backDinnerCard.transform = CGAffineTransform(
            translationX: 0,
            y: 10 * (1 - progress)
        )
        .scaledBy(x: backScale, y: backScale)
        backDinnerCard.alpha = 0.88 + 0.12 * progress
    }

    private func completePanDismissal(
        direction: CGFloat,
        translation: CGPoint
    ) {
        let card = frontDinnerCard
        let revealedCard = backDinnerCard
        let distance = max(view.bounds.width, card.bounds.width) * 1.15

        UIView.animate(
            withDuration: 0.28,
            delay: 0,
            options: [.curveEaseIn, .beginFromCurrentState],
            animations: {
                card.alpha = 0
                card.transform = CGAffineTransform(
                    translationX: direction * distance,
                    y: translation.y * 0.2 - distance * 0.18
                )
                .rotated(by: direction * 0.34)
                .scaledBy(x: 0.86, y: 0.86)
                revealedCard.alpha = 1
                revealedCard.transform = .identity
            },
            completion: { [weak self] finished in
                guard let self = self else { return }
                guard finished else {
                    self.restoreDraggedCards()
                    return
                }
                self.frontDinnerCard = revealedCard
                self.backDinnerCard = card
                self.cardContainer.insertSubview(card, belowSubview: revealedCard)
                self.prepareAsBackCard(card)
                self.dismissPlanAction.accept(())
                self.finishCardTransition()
            }
        )
    }

    private func restoreDraggedCards() {
        let card = frontDinnerCard
        let revealedCard = backDinnerCard
        UIView.animate(
            withDuration: 0.3,
            delay: 0,
            usingSpringWithDamping: 0.82,
            initialSpringVelocity: 0.4,
            options: [.beginFromCurrentState, .curveEaseOut],
            animations: {
                card.alpha = 1
                card.transform = .identity
                revealedCard.alpha = 0.88
                revealedCard.transform = CGAffineTransform(
                    translationX: 0,
                    y: 10
                )
                .scaledBy(x: 0.96, y: 0.96)
            },
            completion: { [weak self] _ in
                guard let self = self else { return }
                self.finishCardTransition()
            }
        )
    }

    private func finishCardTransition() {
        dismissButton.isEnabled = true
        joinButton.isEnabled = true
        isCardTransitioning = false
    }

    private func prepareAsBackCard(_ card: DiscoverDinnerCardView) {
        card.alpha = 0.88
        card.transform = CGAffineTransform(
            translationX: 0,
            y: 10
        )
        .scaledBy(x: 0.96, y: 0.96)
    }
}

extension DiscoverViewController: UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard
            gestureRecognizer === cardPanGesture,
            let panGesture = gestureRecognizer as? UIPanGestureRecognizer,
            !isCardTransitioning,
            !cardContainer.isHidden
        else {
            return false
        }
        let velocity = panGesture.velocity(in: cardContainer)
        return abs(velocity.x) > abs(velocity.y)
    }
}

private final class DiscoverMyDinnersControl: UIControl {
    override init(frame: CGRect) {
        super.init(frame: frame)

        let iconView = UIImageView(
            image: UIImage(named: "discover_calendar")?.withRenderingMode(.alwaysOriginal)
        )
        iconView.contentMode = .scaleAspectFit

        let titleLabel = UILabel()
        titleLabel.text = "Mis cenas"
        titleLabel.textColor = AppTheme.secondaryText
        titleLabel.font = AppTheme.roundedFont(size: 16, weight: .regular)

        let stack = UIStackView(arrangedSubviews: [iconView, titleLabel])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 9
        stack.isUserInteractionEnabled = false
        addSubview(stack)

        stack.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        iconView.snp.makeConstraints { make in
            make.width.height.equalTo(24)
        }

        accessibilityLabel = "Mis cenas"
        accessibilityTraits = .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }
}

private final class DiscoverLocationControl: UIControl {
    private let cityLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 15, weight: .regular)
        return label
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)

        let locationImage = UIImageView(
            image: UIImage(named: "discover_location")?.withRenderingMode(.alwaysOriginal)
        )
        locationImage.contentMode = .scaleAspectFit
        let chevron = UIImageView(
            image: UIImage(named: "profile_disclosure")?.withRenderingMode(.alwaysOriginal)
        )
        chevron.transform = CGAffineTransform(rotationAngle: .pi / 2)
        chevron.contentMode = .scaleAspectFit

        let stack = UIStackView(arrangedSubviews: [locationImage, cityLabel, chevron])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 9
        stack.isUserInteractionEnabled = false
        addSubview(stack)
        stack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(
                UIEdgeInsets(top: 8, left: 14, bottom: 8, right: 14)
            )
        }
        locationImage.snp.makeConstraints { make in
            make.width.height.equalTo(16)
        }
        chevron.snp.makeConstraints { make in
            make.width.equalTo(12)
        }
        accessibilityTraits = .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    func update(city: String) {
        cityLabel.text = city
        accessibilityLabel = "Ubicación, \(city)"
    }
}
