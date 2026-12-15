import RxCocoa
import RxSwift
import SnapKit
import UIKit

protocol CoinPackageSelectionCoordinating: AnyObject {
    func handleCoinPackageSelectionRoute(_ route: CoinPackageSelectionRoute)
}

final class CoinPackageSelectionViewController: BaseViewController<CoinPackageSelectionViewModel> {
    private weak var coordinator: CoinPackageSelectionCoordinating?
    private let closeRelay = PublishRelay<Void>()
    private let optionRelay = PublishRelay<String>()
    private let actionRelay = PublishRelay<Void>()
    private var optionDisposeBag = DisposeBag()

    private let grabber: UIView = {
        let view = UIView()
        view.backgroundColor = AppTheme.secondaryText.withAlphaComponent(0.6)
        view.layer.cornerRadius = 2.5
        return view
    }()
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = "Compra de monedas"
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 28, weight: .bold)
        return label
    }()
    private let closeButton = CoinPackageSelectionViewController.makeCloseButton()
    private let scrollView: UIScrollView = {
        let view = UIScrollView()
        view.showsVerticalScrollIndicator = false
        view.alwaysBounceVertical = true
        return view
    }()
    private let contentStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        return stack
    }()
    private let subtitleLabel: UILabel = {
        let label = UILabel()
        label.text = "Las monedas son solo para enviar regalos especiales a tus amistades."
        label.textColor = UIColor(white: 0.82, alpha: 1)
        label.font = AppTheme.roundedFont(size: 19, weight: .regular)
        label.numberOfLines = 0
        return label
    }()
    private let optionsStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 12
        return stack
    }()
    private let noticeView = CoinSheetNoticeView(
        text: "Apple procesa tu pago de forma segura. Las monedas se agregan cuando el pedido llega a Mo6ki."
    )
    private let actionButton = GradientButton(
        title: "Continuar con Apple",
        icon: UIImage(named: "right_arrow_icon")?.withRenderingMode(.alwaysOriginal),
        iconPlacement: .trailing
    )
    private let footerLabel: UILabel = {
        let label = UILabel()
        label.text = "Los paquetes de monedas son compras consumibles y pueden adquirirse más de una vez."
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 15, weight: .regular)
        label.numberOfLines = 0
        label.setLineSpacing(5)
        return label
    }()

    init(
        viewModel: CoinPackageSelectionViewModel,
        coordinator: CoinPackageSelectionCoordinating
    ) {
        self.coordinator = coordinator
        super.init(viewModel: viewModel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func configureAppearance() {
        super.configureAppearance()
        view.backgroundColor = UIColor(red: 0.16, green: 0.16, blue: 0.18, alpha: 1)
    }

    override func buildViewHierarchy() {
        super.buildViewHierarchy()
        [grabber, titleLabel, closeButton, scrollView].forEach(view.addSubview)
        scrollView.addSubview(contentStack)
        [subtitleLabel, optionsStack, noticeView, actionButton, footerLabel]
            .forEach(contentStack.addArrangedSubview)
        contentStack.setCustomSpacing(26, after: subtitleLabel)
        contentStack.setCustomSpacing(28, after: optionsStack)
        contentStack.setCustomSpacing(18, after: noticeView)
        contentStack.setCustomSpacing(16, after: actionButton)

        closeButton.rx.tap.bind(to: closeRelay).disposed(by: disposeBag)
        actionButton.rx.tap.bind(to: actionRelay).disposed(by: disposeBag)
    }

    override func makeConstraints() {
        super.makeConstraints()
        grabber.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.centerX.equalToSuperview()
            make.width.equalTo(44)
            make.height.equalTo(5)
        }
        titleLabel.snp.makeConstraints { make in
            make.top.equalTo(grabber.snp.bottom).offset(12)
            make.leading.equalTo(view.safeAreaLayoutGuide).offset(24)
            make.trailing.lessThanOrEqualTo(closeButton.snp.leading).offset(-12)
        }
        closeButton.snp.makeConstraints { make in
            make.top.equalTo(grabber.snp.bottom).offset(10)
            make.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
            make.width.height.equalTo(52)
        }
        scrollView.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(36)
            make.leading.trailing.bottom.equalTo(view.safeAreaLayoutGuide)
        }
        contentStack.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide).inset(
                UIEdgeInsets(top: 0, left: 24, bottom: 24, right: 24)
            )
            make.width.equalTo(scrollView.frameLayoutGuide).inset(24)
        }
        actionButton.snp.makeConstraints { make in
            make.height.greaterThanOrEqualTo(58)
        }
    }

    override func bindViewModel() {
        super.bindViewModel()
        let output = viewModel.transform(input: .init(
            closeTapped: closeRelay.asObservable(),
            optionSelected: optionRelay.asObservable(),
            actionTapped: actionRelay.asObservable()
        ))
        output.content
            .drive(with: self) { owner, content in
                owner.render(content)
            }
            .disposed(by: disposeBag)
        output.isActionEnabled
            .drive(actionButton.rx.isEnabled)
            .disposed(by: disposeBag)
        output.isPurchasing
            .drive(with: self) { owner, isPurchasing in
                owner.actionButton.update(
                    title: isPurchasing ? "Procesando compra…" : "Continuar con Apple"
                )
                owner.closeButton.isEnabled = !isPurchasing
            }
            .disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in
                owner.showError(title: "Compra no completada", message: message)
            }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                owner.coordinator?.handleCoinPackageSelectionRoute(route)
            }
            .disposed(by: disposeBag)
    }

    private func render(_ content: CoinPackageSelectionContent) {
        optionDisposeBag = DisposeBag()
        optionsStack.arrangedSubviews.forEach { view in
            optionsStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        content.options.forEach { option in
            let control = CoinPackageOptionControl(
                option: option,
                selected: option.code == content.selectedCode
            )
            optionsStack.addArrangedSubview(control)
            control.rx.controlEvent(.touchUpInside)
                .map { option.code }
                .bind(to: optionRelay)
                .disposed(by: optionDisposeBag)
        }
    }

    private static func makeCloseButton() -> UIButton {
        let button = UIButton(type: .system)
        button.backgroundColor = AppTheme.fieldBorder.withAlphaComponent(0.65)
        button.tintColor = .white
        button.setImage(
            UIImage(
                systemName: "xmark",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .regular)
            ),
            for: .normal
        )
        button.layer.cornerRadius = 26
        button.accessibilityLabel = "Cerrar"
        return button
    }
}

private final class CoinPackageOptionControl: UIControl {
    private let gradientLayer = CAGradientLayer()
    private let borderMask = CAShapeLayer()

    init(option: CoinPurchaseOption, selected: Bool) {
        super.init(frame: .zero)
        accessibilityLabel = "\(option.title), \(option.priceDisplay)"
        accessibilityTraits = selected ? [.button, .selected] : .button
        backgroundColor = selected
            ? UIColor(red: 0.25, green: 0.17, blue: 0.21, alpha: 1)
            : .clear
        layer.cornerRadius = 20
        layer.borderWidth = selected ? 0 : 1
        layer.borderColor = AppTheme.fieldBorder.cgColor

        gradientLayer.colors = [AppTheme.gradientStart.cgColor, AppTheme.gradientEnd.cgColor]
        gradientLayer.startPoint = CGPoint(x: 0, y: 0.5)
        gradientLayer.endPoint = CGPoint(x: 1, y: 0.5)
        gradientLayer.mask = borderMask
        gradientLayer.isHidden = !selected
        layer.insertSublayer(gradientLayer, at: 0)

        let coinView = UIImageView(
            image: UIImage(named: "gift_coin")?.withRenderingMode(.alwaysOriginal)
        )
        coinView.contentMode = .scaleAspectFit
        let titleLabel = UILabel()
        titleLabel.text = option.title
        titleLabel.textColor = selected ? AppTheme.primaryText : AppTheme.secondaryText
        titleLabel.font = AppTheme.roundedFont(size: 18, weight: .regular)
        let priceLabel = UILabel()
        priceLabel.text = option.priceDisplay
        priceLabel.textColor = selected ? AppTheme.primaryText : AppTheme.secondaryText
        priceLabel.font = AppTheme.roundedFont(size: 18, weight: .bold)
        priceLabel.textAlignment = .right

        let stack = UIStackView(arrangedSubviews: [coinView, titleLabel, priceLabel])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 14
        stack.isUserInteractionEnabled = false
        addSubview(stack)
        stack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(
                UIEdgeInsets(top: 19, left: 20, bottom: 19, right: 20)
            )
        }
        coinView.snp.makeConstraints { make in
            make.width.height.equalTo(28)
        }
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        priceLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradientLayer.frame = bounds
        borderMask.frame = bounds
        borderMask.fillColor = UIColor.clear.cgColor
        borderMask.strokeColor = UIColor.black.cgColor
        borderMask.lineWidth = 2
        borderMask.path = UIBezierPath(
            roundedRect: bounds.insetBy(dx: 1, dy: 1),
            cornerRadius: max(layer.cornerRadius - 1, 0)
        ).cgPath
    }
}

final class CoinSheetNoticeView: UIView {
    private let accentView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor(red: 0.92, green: 0.54, blue: 0.7, alpha: 1)
        return view
    }()
    private let label: UILabel = {
        let label = UILabel()
        label.textColor = UIColor(red: 0.82, green: 0.76, blue: 0.82, alpha: 1)
        label.font = AppTheme.roundedFont(size: 15, weight: .regular)
        label.numberOfLines = 0
        return label
    }()

    init(text: String) {
        super.init(frame: .zero)
        label.text = text
        label.setLineSpacing(5)
        backgroundColor = UIColor(red: 0.23, green: 0.22, blue: 0.25, alpha: 1)
        addSubview(accentView)
        addSubview(label)
        accentView.snp.makeConstraints { make in
            make.leading.top.bottom.equalToSuperview()
            make.width.equalTo(2)
        }
        label.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview().inset(16)
            make.leading.equalTo(accentView.snp.trailing).offset(16)
            make.trailing.equalToSuperview().inset(16)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

