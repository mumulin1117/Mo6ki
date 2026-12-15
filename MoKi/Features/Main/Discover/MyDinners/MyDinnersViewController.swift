import RxCocoa
import RxSwift
import SnapKit
import UIKit

protocol MyDinnersCoordinating: AnyObject {
    func showCreatePlan()
    func showPlanDetails(id: UUID)
    func showSentInvitationDetails(id: UUID)
}

final class MyDinnersViewController: BaseViewController<MyDinnersViewModel> {
    private weak var coordinator: MyDinnersCoordinating?
    private let imageLoader: RemoteImageLoading
    private let categorySelectedAction = PublishRelay<Int>()
    private let planTappedAction = PublishRelay<UUID>()
    private let segmentControl = MyDinnersSegmentControl()
    private let pageViewController = UIPageViewController(
        transitionStyle: .scroll,
        navigationOrientation: .horizontal
    )
    private var pageControllers: [UIViewController] = []
    private var pageViews: [MyDinnersListView] = []
    private var visiblePageIndex = MyDinnersCategory.upcoming.rawValue
    private var hasBoundInitialSelection = false

    private let headlineLabel: UILabel = {
        let label = UILabel()
        label.text = "Tu próxima\nbuena velada."
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 34, weight: .bold)
        label.numberOfLines = 0
        return label
    }()

    private let createButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(
            UIImage(named: "plan_dinner_with_friends")?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        button.accessibilityLabel = "Planear una cena con amistades"
        return button
    }()

    private let loadingIndicator: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .medium)
        view.color = AppTheme.primaryText
        view.hidesWhenStopped = true
        return view
    }()

    init(
        viewModel: MyDinnersViewModel,
        imageLoader: RemoteImageLoading,
        coordinator: MyDinnersCoordinating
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
        navigationItem.title = "Mis cenas"
        navigationItem.largeTitleDisplayMode = .never
    }

    override func buildViewHierarchy() {
        super.buildViewHierarchy()
        pageViewController.dataSource = self
        pageViewController.delegate = self

        pageViews = MyDinnersCategory.allCases.map { category in
            let page = MyDinnersListView(
                category: category,
                imageLoader: imageLoader,
                onPlanTapped: { [weak self] id in
                    guard let self = self else { return }
                    self.planTappedAction.accept(id)
                }
            )
            return page
        }
        pageControllers = pageViews.map { page in
            let controller = UIViewController()
            controller.view.backgroundColor = AppTheme.background
            controller.view.addSubview(page)
            page.snp.makeConstraints { $0.edges.equalToSuperview() }
            return controller
        }

        let headlineRow = UIStackView(arrangedSubviews: [headlineLabel, UIView(), createButton])
        headlineRow.axis = .horizontal
        headlineRow.alignment = .center
        headlineRow.spacing = 16

        view.addSubview(headlineRow)
        view.addSubview(segmentControl)
        addChild(pageViewController)
        view.addSubview(pageViewController.view)
        pageViewController.didMove(toParent: self)
        pageViewController.view.subviews
            .compactMap { $0 as? UIScrollView }
            .first?
            .isDirectionalLockEnabled = true
        view.addSubview(loadingIndicator)

        if let initialController = pageControllers.first {
            pageViewController.setViewControllers(
                [initialController],
                direction: .forward,
                animated: false
            )
        }

        headlineRow.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(22)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
        }
        createButton.snp.makeConstraints { make in
            make.width.height.equalTo(56)
        }
        segmentControl.snp.makeConstraints { make in
            make.top.equalTo(headlineRow.snp.bottom).offset(26)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
            make.height.equalTo(64)
        }
        pageViewController.view.snp.makeConstraints { make in
            make.top.equalTo(segmentControl.snp.bottom).offset(12)
            make.leading.trailing.bottom.equalTo(view.safeAreaLayoutGuide)
        }
        loadingIndicator.snp.makeConstraints { make in
            make.center.equalTo(pageViewController.view)
        }
    }

    override func bindViewModel() {
        super.bindViewModel()
        segmentControl.rx.controlEvent(.valueChanged)
            .map { [weak segmentControl] in segmentControl?.selectedIndex ?? 0 }
            .bind(to: categorySelectedAction)
            .disposed(by: disposeBag)

        let output = viewModel.transform(
            input: .init(
                load: .just(()),
                categorySelected: categorySelectedAction.asObservable(),
                createPlanTapped: createButton.rx.tap.asObservable(),
                planTapped: planTappedAction.asObservable()
            )
        )
        output.content
            .drive(with: self) { owner, content in
                owner.segmentControl.update(counts: content.counts)
                for (index, page) in owner.pageViews.enumerated() {
                    let items = content.pages.indices.contains(index) ? content.pages[index] : []
                    page.update(items: items)
                }
            }
            .disposed(by: disposeBag)
        output.selectedIndex
            .drive(with: self) { owner, index in
                owner.applySelectedIndex(index)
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
                owner.showError(title: "No se pudieron cargar tus cenas", message: message)
            }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                switch route {
                case .createPlan:
                    owner.coordinator?.showCreatePlan()
                case let .planDetails(id):
                    owner.coordinator?.showPlanDetails(id: id)
                case let .sentInvitationDetails(id):
                    owner.coordinator?.showSentInvitationDetails(id: id)
                }
            }
            .disposed(by: disposeBag)
    }

    private func applySelectedIndex(_ index: Int) {
        guard pageControllers.indices.contains(index) else { return }
        let animated = hasBoundInitialSelection
        segmentControl.setSelectedIndex(index, animated: animated)
        guard index != visiblePageIndex else {
            hasBoundInitialSelection = true
            return
        }

        let direction: UIPageViewController.NavigationDirection = index > visiblePageIndex
            ? .forward
            : .reverse
        visiblePageIndex = index
        pageViewController.setViewControllers(
            [pageControllers[index]],
            direction: direction,
            animated: animated
        )
        hasBoundInitialSelection = true
    }
}

extension MyDinnersViewController: UIPageViewControllerDataSource {
    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerBefore viewController: UIViewController
    ) -> UIViewController? {
        guard let index = pageControllers.firstIndex(where: { $0 === viewController }) else {
            return nil
        }
        let previousIndex = index - 1
        return pageControllers.indices.contains(previousIndex)
            ? pageControllers[previousIndex]
            : nil
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerAfter viewController: UIViewController
    ) -> UIViewController? {
        guard let index = pageControllers.firstIndex(where: { $0 === viewController }) else {
            return nil
        }
        let nextIndex = index + 1
        return pageControllers.indices.contains(nextIndex)
            ? pageControllers[nextIndex]
            : nil
    }
}

extension MyDinnersViewController: UIPageViewControllerDelegate {
    func pageViewController(
        _ pageViewController: UIPageViewController,
        didFinishAnimating finished: Bool,
        previousViewControllers: [UIViewController],
        transitionCompleted completed: Bool
    ) {
        guard completed,
              let visibleController = pageViewController.viewControllers?.first,
              let index = pageControllers.firstIndex(where: { $0 === visibleController })
        else {
            return
        }
        visiblePageIndex = index
        categorySelectedAction.accept(index)
    }
}

private final class MyDinnersListView: UIView, UITableViewDataSource, UITableViewDelegate {
    private let imageLoader: RemoteImageLoading
    private let onPlanTapped: (UUID) -> Void
    private var items: [MyDinnerCardContent] = []
    private let tableView: UITableView = {
        let view = UITableView(frame: .zero, style: .plain)
        view.backgroundColor = .clear
        view.separatorStyle = .none
        view.showsVerticalScrollIndicator = false
        view.isDirectionalLockEnabled = true
        view.alwaysBounceHorizontal = false
        view.estimatedRowHeight = 430
        view.rowHeight = UITableView.automaticDimension
        view.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: 20, right: 0)
        return view
    }()
    private let emptyStateView = AppEmptyStateView(kind: .myPlans)

    init(
        category: MyDinnersCategory,
        imageLoader: RemoteImageLoading,
        onPlanTapped: @escaping (UUID) -> Void
    ) {
        self.imageLoader = imageLoader
        self.onPlanTapped = onPlanTapped
        super.init(frame: .zero)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(
            MyDinnerCardCell.self,
            forCellReuseIdentifier: MyDinnerCardCell.reuseIdentifier
        )
        tableView.accessibilityLabel = "Cenas \(category.title.lowercased())"
        addSubview(tableView)
        addSubview(emptyStateView)
        tableView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        emptyStateView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.leading.trailing.equalToSuperview().inset(32)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    func update(items: [MyDinnerCardContent]) {
        self.items = items
        emptyStateView.isHidden = !items.isEmpty
        tableView.isHidden = items.isEmpty
        tableView.reloadData()
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    func tableView(
        _ tableView: UITableView,
        cellForRowAt indexPath: IndexPath
    ) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(
            withIdentifier: MyDinnerCardCell.reuseIdentifier,
            for: indexPath
        ) as? MyDinnerCardCell else {
            return UITableViewCell()
        }
        cell.update(content: items[indexPath.row], imageLoader: imageLoader)
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        onPlanTapped(items[indexPath.row].id)
    }
}
