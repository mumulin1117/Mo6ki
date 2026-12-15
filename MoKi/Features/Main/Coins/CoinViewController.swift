import RxCocoa
import RxSwift
import SnapKit
import UIKit

protocol CoinCoordinating: AnyObject {
    func handleCoinRoute(_ route: CoinRoute)
}

final class CoinViewController: BaseViewController<CoinViewModel> {
    private weak var coordinator: CoinCoordinating?
    private let loadRelay = PublishRelay<Void>()
    private let activityRelay = PublishRelay<Void>()
    private let getCoinsRelay = PublishRelay<Void>()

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
    private let eyebrowLabel: UILabel = {
        let label = UILabel()
        label.text = "PEQUEÑOS GESTOS, CONEXIONES REALES"
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 14, weight: .medium)
        label.numberOfLines = 0
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.78
        return label
    }()
    private let heroLabel: UILabel = {
        let label = UILabel()
        label.text = "Un pequeño gesto\nhace la diferencia."
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 38, weight: .bold)
        label.numberOfLines = 0
        return label
    }()
    private let heroImageView: UIImageView = {
        let view = UIImageView(
            image: UIImage(named: "coin_friendly_bubbles")?.withRenderingMode(.alwaysOriginal)
        )
        view.contentMode = .scaleAspectFit
        view.accessibilityLabel = "Dos burbujas de conversación amistosas"
        return view
    }()
    private let balanceContainer = UIView()
    private let coinImageView: UIImageView = {
        let view = UIImageView(
            image: UIImage(named: "gift_coin")?.withRenderingMode(.alwaysOriginal)
        )
        view.contentMode = .scaleAspectFit
        return view
    }()
    private let balanceLabel: UILabel = {
        let label = UILabel()
        label.text = "—"
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 54, weight: .bold)
        return label
    }()
    private let coinsLabel: UILabel = {
        let label = UILabel()
        label.text = "monedas"
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 23, weight: .regular)
        return label
    }()
    private let messageLabel: UILabel = {
        let label = UILabel()
        label.text = "Envía un agradecimiento a quien hizo\nespecial tu velada."
        label.textColor = UIColor(white: 0.8, alpha: 1)
        label.font = AppTheme.roundedFont(size: 20, weight: .regular)
        label.textAlignment = .center
        label.numberOfLines = 0
        return label
    }()
    private let getCoinsButton = GradientButton(
        title: "Obtener monedas",
        icon: UIImage(named: "gift_coin")?.withRenderingMode(.alwaysOriginal)
    )
    private let activityButton = CoinActivityNavigationControl()
    private let divider: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor(white: 0.27, alpha: 1)
        return view
    }()
    private let disclaimerLabel: UILabel = {
        let label = UILabel()
        label.text = "Las monedas son solo para regalos virtuales. No vencen ni pueden transferirse o canjearse por dinero. Los mensajes y el registro a cenas son gratuitos."
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 15, weight: .regular)
        label.numberOfLines = 0
        label.setLineSpacing(6)
        return label
    }()
    private let loadingIndicator: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .large)
        view.color = AppTheme.primaryText
        view.hidesWhenStopped = true
        return view
    }()

    init(viewModel: CoinViewModel, coordinator: CoinCoordinating) {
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
        navigationItem.title = "Tus monedas"
        navigationItem.largeTitleDisplayMode = .never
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

        let balanceStack = UIStackView(arrangedSubviews: [coinImageView, balanceLabel, coinsLabel])
        balanceStack.axis = .horizontal
        balanceStack.alignment = .center
        balanceStack.spacing = 12
        balanceStack.setCustomSpacing(14, after: balanceLabel)
        balanceContainer.addSubview(balanceStack)
        balanceStack.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview()
            make.centerX.equalToSuperview()
            make.leading.greaterThanOrEqualToSuperview()
            make.trailing.lessThanOrEqualToSuperview()
        }

        [
            eyebrowLabel,
            heroLabel,
            heroImageView,
            balanceContainer,
            messageLabel,
            getCoinsButton,
            activityButton,
            divider,
            disclaimerLabel
        ].forEach(contentStack.addArrangedSubview)

        contentStack.setCustomSpacing(18, after: eyebrowLabel)
        contentStack.setCustomSpacing(42, after: heroLabel)
        contentStack.setCustomSpacing(22, after: heroImageView)
        contentStack.setCustomSpacing(24, after: balanceContainer)
        contentStack.setCustomSpacing(22, after: messageLabel)
        contentStack.setCustomSpacing(18, after: getCoinsButton)
        contentStack.setCustomSpacing(12, after: activityButton)
        contentStack.setCustomSpacing(12, after: divider)

        activityButton.rx.controlEvent(.touchUpInside)
            .bind(to: activityRelay)
            .disposed(by: disposeBag)
        getCoinsButton.rx.tap
            .bind(to: getCoinsRelay)
            .disposed(by: disposeBag)
    }

    override func makeConstraints() {
        super.makeConstraints()
        scrollView.snp.makeConstraints { make in
            make.edges.equalTo(view.safeAreaLayoutGuide)
        }
        contentStack.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide).inset(
                UIEdgeInsets(top: 30, left: 24, bottom: 34, right: 24)
            )
            make.width.equalTo(scrollView.frameLayoutGuide).inset(24)
        }
        heroImageView.snp.makeConstraints { make in
            make.height.equalTo(120)
        }
        coinImageView.snp.makeConstraints { make in
            make.width.height.equalTo(42)
        }
        divider.snp.makeConstraints { make in
            make.height.equalTo(1 / UIScreen.main.scale)
        }
        getCoinsButton.snp.makeConstraints { make in
            make.height.greaterThanOrEqualTo(58)
        }
        loadingIndicator.snp.makeConstraints { make in
            make.center.equalTo(view.safeAreaLayoutGuide)
        }
    }

    override func bindViewModel() {
        super.bindViewModel()
        let output = viewModel.transform(input: .init(
            load: loadRelay.asObservable(),
            getCoinsTapped: getCoinsRelay.asObservable(),
            activityTapped: activityRelay.asObservable()
        ))
        output.content
            .compactMap { $0 }
            .drive(with: self) { owner, content in
                owner.balanceLabel.text = content.balanceText
            }
            .disposed(by: disposeBag)
        output.isLoading
            .drive(with: self) { owner, isLoading in
                isLoading
                    ? owner.loadingIndicator.startAnimating()
                    : owner.loadingIndicator.stopAnimating()
            }
            .disposed(by: disposeBag)
        output.canPurchase
            .drive(getCoinsButton.rx.isEnabled)
            .disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in
                owner.showError(title: "No se pudieron cargar tus monedas", message: message)
            }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                owner.coordinator?.handleCoinRoute(route)
            }
            .disposed(by: disposeBag)
    }
}

private final class CoinActivityNavigationControl: UIControl {
    private let iconView: UIImageView = {
        let view = UIImageView(
            image: UIImage(named: "clock_icon_white")?.withRenderingMode(.alwaysOriginal)
        )
        view.contentMode = .scaleAspectFit
        return view
    }()
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = "Actividad de monedas"
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 20, weight: .medium)
        return label
    }()
    private let disclosureView: UIImageView = {
        let view = UIImageView(
            image: UIImage(named: "profile_disclosure")?.withRenderingMode(.alwaysOriginal)
        )
        view.contentMode = .scaleAspectFit
        return view
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        accessibilityLabel = "Actividad de monedas"
        accessibilityTraits = .button

        let stack = UIStackView(arrangedSubviews: [iconView, titleLabel, disclosureView])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 16
        stack.isUserInteractionEnabled = false
        addSubview(stack)
        stack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(UIEdgeInsets(top: 14, left: 2, bottom: 14, right: 2))
        }
        iconView.snp.makeConstraints { make in
            make.width.height.equalTo(26)
        }
        disclosureView.snp.makeConstraints { make in
            make.width.equalTo(10)
            make.height.equalTo(18)
        }
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}


