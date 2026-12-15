import UIKit
import SnapKit
import RxCocoa
import RxSwift

protocol FriendsCoordinating: AnyObject {
    func handleFriendsRoute(_ route: FriendsRoute)
}

final class FriendsViewController: BaseViewController<FriendsViewModel>, NavigationBarHidden {
    private let imageLoader: RemoteImageLoading
    private weak var coordinator: FriendsCoordinating?
    private let contentContainer = UIView()
    private let fixedHeaderStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        return stack
    }()
    private let scrollView: UIScrollView = {
        let view = UIScrollView()
        view.alwaysBounceVertical = true
        view.keyboardDismissMode = .interactive
        view.showsVerticalScrollIndicator = false
        return view
    }()
    private let dismissKeyboardTapGesture: UITapGestureRecognizer = {
        let gesture = UITapGestureRecognizer()
        gesture.cancelsTouchesInView = false
        return gesture
    }()
    private let contentStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        return stack
    }()
    private let eyebrowLabel: UILabel = {
        let label = UILabel()
        label.textColor = UIColor(red: 1, green: 0.35, blue: 0.57, alpha: 1)
        label.font = AppTheme.roundedFont(size: 15, weight: .bold)
        label.attributedText = NSAttributedString(
            string: "BUENA COMPAÑÍA, SIEMPRE CERCA",
            attributes: [.kern: 2.1]
        )
        return label
    }()
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = "Tu gente."
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 42, weight: .bold)
        label.adjustsFontForContentSizeCategory = true
        return label
    }()
    private let summaryLabel: UILabel = {
        let label = UILabel()
        label.text = "0 amistades · Más veladas juntos"
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 18, weight: .regular)
        return label
    }()
    private let searchField = AppSearchTextField(
        placeholder: "Buscar amistades y compañeros de mesa",
        accessibilityLabel: "Buscar amistades y compañeros de mesa"
    )
    private let requestBannersStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 12
        stack.isHidden = true
        return stack
    }()
    private let acceptRequestRelay = PublishRelay<Int>()
    private let dismissRequestRelay = PublishRelay<Int>()
    private let profileTappedRelay = PublishRelay<Int>()
    private var requestBannerDisposeBag = DisposeBag()
    private var requestBanners: [FriendRequestBannerView] = []
    private let friendsHeader = FriendsSectionHeaderView(title: "Tus amistades")
    private let friendsGrid = UIStackView()
    private let friendsEmptyView = FriendsEmptyStateView()
    private let tablematesTitleLabel: UILabel = {
        let label = UILabel()
        label.text = "De tu última mesa"
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 25, weight: .bold)
        label.numberOfLines = 0
        return label
    }()
    private let tablematesSubtitleLabel: UILabel = {
        let label = UILabel()
        label.text = "Una cara conocida. Una nueva conexión."
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 17, weight: .regular)
        label.numberOfLines = 0
        return label
    }()
    private let tablematesGrid = UIStackView()
    private let tablematesEmptyView = FriendsEmptyStateView()
    private let footerLabel: UILabel = {
        let label = UILabel()
        label.text = "Solo las amistades pueden enviar mensajes o regalos."
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 15, weight: .regular)
        label.numberOfLines = 0
        return label
    }()
    private let loadingIndicator: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .medium)
        view.color = AppTheme.primaryText
        view.hidesWhenStopped = true
        return view
    }()

    init(
        viewModel: FriendsViewModel,
        imageLoader: RemoteImageLoading,
        coordinator: FriendsCoordinating
    ) {
        self.imageLoader = imageLoader
        self.coordinator = coordinator
        super.init(viewModel: viewModel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func configureAppearance() {
        super.configureAppearance()
        view.backgroundColor = AppTheme.background
        [friendsGrid, tablematesGrid].forEach { grid in
            grid.axis = .vertical
            grid.alignment = .fill
            grid.spacing = 12
        }
    }

    override func buildViewHierarchy() {
        super.buildViewHierarchy()

        [eyebrowLabel, titleLabel, summaryLabel].forEach(
            fixedHeaderStack.addArrangedSubview
        )
        fixedHeaderStack.setCustomSpacing(18, after: eyebrowLabel)

        let tablematesHeader = UIStackView(
            arrangedSubviews: [tablematesTitleLabel, tablematesSubtitleLabel]
        )
        tablematesHeader.axis = .vertical
        tablematesHeader.alignment = .leading
        tablematesHeader.spacing = 9

        [
            searchField,
            requestBannersStack,
            friendsHeader,
            friendsGrid,
            friendsEmptyView,
            tablematesHeader,
            tablematesGrid,
            tablematesEmptyView,
            footerLabel
        ].forEach(contentStack.addArrangedSubview)

        contentStack.setCustomSpacing(28, after: searchField)
        contentStack.setCustomSpacing(24, after: requestBannersStack)
        contentStack.setCustomSpacing(14, after: friendsHeader)
        contentStack.setCustomSpacing(14, after: friendsGrid)
        contentStack.setCustomSpacing(28, after: friendsEmptyView)
        contentStack.setCustomSpacing(16, after: tablematesHeader)
        contentStack.setCustomSpacing(14, after: tablematesGrid)
        contentStack.setCustomSpacing(18, after: tablematesEmptyView)

        view.addSubview(fixedHeaderStack)
        view.addSubview(contentContainer)
        contentContainer.addSubview(scrollView)
        scrollView.addSubview(contentStack)
        view.addSubview(loadingIndicator)
        view.addGestureRecognizer(dismissKeyboardTapGesture)
    }

    override func makeConstraints() {
        super.makeConstraints()
        fixedHeaderStack.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(16)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
        }
        contentContainer.snp.makeConstraints { make in
            make.top.equalTo(fixedHeaderStack.snp.bottom).offset(24)
            make.leading.trailing.bottom.equalTo(view.safeAreaLayoutGuide)
        }
        scrollView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        contentStack.snp.makeConstraints { make in
            make.top.equalTo(scrollView.contentLayoutGuide)
            make.leading.trailing.equalTo(scrollView.frameLayoutGuide).inset(24)
            make.bottom.equalTo(scrollView.contentLayoutGuide).inset(28)
        }
        loadingIndicator.snp.makeConstraints { make in
            make.center.equalTo(view.safeAreaLayoutGuide)
        }
    }

    override func bindViewModel() {
        super.bindViewModel()

        searchField.rx.controlEvent(.editingDidEndOnExit)
            .bind(with: self) { owner, _ in
                owner.searchField.resignFirstResponder()
            }
            .disposed(by: disposeBag)

        dismissKeyboardTapGesture.rx.event
            .bind(with: self) { owner, gesture in
                let location = gesture.location(in: owner.searchField)
                guard !owner.searchField.bounds.contains(location) else { return }
                owner.view.endEditing(true)
            }
            .disposed(by: disposeBag)

        let output = viewModel.transform(
            input: .init(
                load: .just(()),
                searchText: searchField.rx.text.orEmpty.asObservable(),
                acceptRequestTapped: acceptRequestRelay.asObservable(),
                dismissRequestTapped: dismissRequestRelay.asObservable(),
                profileTapped: profileTappedRelay.asObservable()
            )
        )

        output.summary
            .drive(summaryLabel.rx.text)
            .disposed(by: disposeBag)

        output.friends
            .drive(with: self) { owner, content in
                owner.friendsHeader.update(count: content.people.count)
                owner.render(
                    content.people,
                    in: owner.friendsGrid,
                    style: .friend
                )
                owner.friendsEmptyView.update(message: content.emptyMessage)
            }
            .disposed(by: disposeBag)

        output.recentTablemates
            .drive(with: self) { owner, content in
                owner.render(
                    content.people,
                    in: owner.tablematesGrid,
                    style: .tablemate
                )
                owner.tablematesEmptyView.update(message: content.emptyMessage)
            }
            .disposed(by: disposeBag)

        output.incomingRequests
            .drive(with: self) { owner, requests in
                owner.requestBannersStack.isHidden = requests.isEmpty
                owner.contentStack.setCustomSpacing(
                    requests.isEmpty ? 28 : 8,
                    after: owner.searchField
                )
                owner.renderRequests(requests)
            }
            .disposed(by: disposeBag)

        output.isLoading
            .drive(with: self) { owner, isLoading in
                isLoading ? owner.loadingIndicator.startAnimating()
                    : owner.loadingIndicator.stopAnimating()
            }
            .disposed(by: disposeBag)

        output.isRequestActionLoading
            .drive(with: self) { owner, isLoading in
                owner.requestBanners.forEach {
                    $0.setActionLoading(isLoading)
                }
            }
            .disposed(by: disposeBag)

        output.errorMessage
            .emit(with: self) { owner, message in
                owner.showToast(message: message)
            }
            .disposed(by: disposeBag)

        output.route
            .emit(with: self) { owner, route in
                owner.coordinator?.handleFriendsRoute(route)
            }
            .disposed(by: disposeBag)
    }

    private func render(
        _ people: [FriendPerson],
        in grid: UIStackView,
        style: FriendPersonCardView.Style
    ) {
        grid.arrangedSubviews.forEach { view in
            grid.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        for index in stride(from: 0, to: people.count, by: 2) {
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .top
            row.distribution = .fillEqually
            row.spacing = 12

            let firstCard = makeCard(for: people[index], style: style)
            row.addArrangedSubview(firstCard)
            if people.indices.contains(index + 1) {
                row.addArrangedSubview(makeCard(for: people[index + 1], style: style))
            } else {
                let spacer = UIView()
                spacer.isUserInteractionEnabled = false
                row.addArrangedSubview(spacer)
            }
            grid.addArrangedSubview(row)
        }
    }

    private func renderRequests(_ requests: [IncomingFriendRequest]) {
        requestBannerDisposeBag = DisposeBag()
        requestBanners.removeAll()
        requestBannersStack.arrangedSubviews.forEach { view in
            requestBannersStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        requests.forEach { request in
            let banner = FriendRequestBannerView(imageLoader: imageLoader)
            let businessID = request.requester.businessId
            banner.configure(with: request)
            banner.acceptTap
                .map { businessID }
                .bind(to: acceptRequestRelay)
                .disposed(by: requestBannerDisposeBag)
            banner.dismissTap
                .map { businessID }
                .bind(to: dismissRequestRelay)
                .disposed(by: requestBannerDisposeBag)
            requestBannersStack.addArrangedSubview(banner)
            requestBanners.append(banner)
        }
    }

    private func makeCard(
        for person: FriendPerson,
        style: FriendPersonCardView.Style
    ) -> FriendPersonCardView {
        let card = FriendPersonCardView(imageLoader: imageLoader)
        card.configure(with: person, style: style)
        card.rx.controlEvent(.touchUpInside)
            .map { person.businessId }
            .bind(to: profileTappedRelay)
            .disposed(by: disposeBag)
        card.snp.makeConstraints { make in
            let heightRatio = style == .friend ? 1.34 : 1.06
            make.height.equalTo(card.snp.width).multipliedBy(heightRatio)
        }
        return card
    }
}

private final class FriendsSectionHeaderView: UIView {
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 25, weight: .bold)
        return label
    }()
    private let countLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.accent
        label.backgroundColor = UIColor(red: 0.22, green: 0.19, blue: 0.22, alpha: 1)
        label.font = AppTheme.roundedFont(size: 14, weight: .medium)
        label.textAlignment = .center
        label.layer.cornerRadius = 16
        label.clipsToBounds = true
        return label
    }()

    init(title: String) {
        super.init(frame: .zero)
        titleLabel.text = title
        countLabel.text = "0"

        let stack = UIStackView(arrangedSubviews: [titleLabel, countLabel])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.distribution = .equalSpacing
        addSubview(stack)
        stack.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        countLabel.snp.makeConstraints { make in
            make.width.height.equalTo(32)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    func update(count: Int) {
        countLabel.text = String(count)
        countLabel.accessibilityLabel = "\(count) amistades"
    }
}
