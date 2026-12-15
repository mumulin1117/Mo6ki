import RxCocoa
import RxSwift
import SnapKit
import UIKit

protocol GiftConfirmationCoordinating: AnyObject {
    func handleGiftConfirmationRoute(
        _ route: GiftConfirmationRoute,
        context: ChatDetailContext
    )
}

final class GiftConfirmationViewController:
    BaseViewController<GiftConfirmationViewModel>, SheetContentHeightProviding {
    private weak var coordinator: GiftConfirmationCoordinating?
    private let imageLoader: RemoteImageLoading
    private let closeTap = PublishRelay<Void>()
    private let chooseAnotherTap = PublishRelay<Void>()
    private let confirmTap = PublishRelay<Void>()
    private var imageDisposeBag = DisposeBag()

    private let grabber: UIView = {
        let view = UIView()
        view.backgroundColor = AppTheme.secondaryText.withAlphaComponent(0.6)
        view.layer.cornerRadius = 2.5
        return view
    }()
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = "¿Enviar este regalo?"
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 28, weight: .bold)
        return label
    }()
    private let closeButton: UIButton = {
        let button = UIButton(type: .system)
        button.backgroundColor = AppTheme.fieldBorder.withAlphaComponent(0.65)
        button.tintColor = .white
        button.setImage(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .regular)), for: .normal)
        button.layer.cornerRadius = 26
        return button
    }()
    private let giftImageView: UIImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        return view
    }()
    private let giftNameLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 24, weight: .bold)
        label.textAlignment = .center
        return label
    }()
    private let recipientLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 17, weight: .regular)
        label.textAlignment = .center
        return label
    }()
    private let costTitleLabel = GiftConfirmationViewController.makeRowTitle("Costo")
    private let balanceTitleLabel = GiftConfirmationViewController.makeRowTitle("Saldo después del envío")
    private let costValueLabel = GiftConfirmationViewController.makeRowValue()
    private let balanceValueLabel = GiftConfirmationViewController.makeRowValue()
    private let costCoinView = GiftConfirmationViewController.makeCoinView()
    private let balanceCoinView = GiftConfirmationViewController.makeCoinView()
    private let confirmButton = GradientButton(
        title: "Confirmar y enviar",
        icon: UIImage(named: "gift_white")?.withRenderingMode(.alwaysOriginal),
        iconPlacement: .trailing
    )
    private let chooseAnotherButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitle("Elegir otro regalo", for: .normal)
        button.setTitleColor(AppTheme.primaryText, for: .normal)
        button.titleLabel?.font = AppTheme.roundedFont(size: 17, weight: .regular)
        return button
    }()

    init(
        viewModel: GiftConfirmationViewModel,
        imageLoader: RemoteImageLoading,
        coordinator: GiftConfirmationCoordinating
    ) {
        self.imageLoader = imageLoader
        self.coordinator = coordinator
        super.init(viewModel: viewModel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }

    override func configureAppearance() {
        view.backgroundColor = UIColor(red: 0.16, green: 0.16, blue: 0.18, alpha: 1)
        confirmButton.layer.cornerRadius = 28
    }

    override func buildViewHierarchy() {
        [grabber, titleLabel, closeButton, giftImageView, giftNameLabel, recipientLabel,
         costTitleLabel, costCoinView, costValueLabel, balanceTitleLabel,
         balanceCoinView, balanceValueLabel, confirmButton, chooseAnotherButton]
            .forEach(view.addSubview)
    }

    override func makeConstraints() {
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
        giftImageView.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(30)
            make.centerX.equalToSuperview()
            make.width.height.equalTo(180)
        }
        giftNameLabel.snp.makeConstraints { make in
            make.top.equalTo(giftImageView.snp.bottom).offset(16)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
        }
        recipientLabel.snp.makeConstraints { make in
            make.top.equalTo(giftNameLabel.snp.bottom).offset(6)
            make.leading.trailing.equalTo(giftNameLabel)
        }
        costTitleLabel.snp.makeConstraints { make in
            make.top.equalTo(recipientLabel.snp.bottom).offset(28)
            make.leading.equalTo(view.safeAreaLayoutGuide).offset(24)
        }
        costValueLabel.snp.makeConstraints { make in
            make.centerY.equalTo(costTitleLabel)
            make.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
        }
        costCoinView.snp.makeConstraints { make in
            make.trailing.equalTo(costValueLabel.snp.leading).offset(-8)
            make.centerY.equalTo(costValueLabel)
            make.width.height.equalTo(22)
        }
        balanceTitleLabel.snp.makeConstraints { make in
            make.top.equalTo(costTitleLabel.snp.bottom).offset(28)
            make.leading.equalTo(costTitleLabel)
        }
        balanceValueLabel.snp.makeConstraints { make in
            make.centerY.equalTo(balanceTitleLabel)
            make.trailing.equalTo(costValueLabel)
        }
        balanceCoinView.snp.makeConstraints { make in
            make.trailing.equalTo(balanceValueLabel.snp.leading).offset(-8)
            make.centerY.equalTo(balanceValueLabel)
            make.width.height.equalTo(22)
        }
        confirmButton.snp.makeConstraints { make in
            make.top.equalTo(balanceTitleLabel.snp.bottom).offset(30)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
            make.height.equalTo(56)
        }
        chooseAnotherButton.snp.makeConstraints { make in
            make.top.equalTo(confirmButton.snp.bottom).offset(12)
            make.centerX.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide).inset(18)
            make.height.greaterThanOrEqualTo(44)
        }
    }

    override func bindViewModel() {
        closeButton.rx.tap.bind(to: closeTap).disposed(by: disposeBag)
        chooseAnotherButton.rx.tap.bind(to: chooseAnotherTap).disposed(by: disposeBag)
        confirmButton.rx.tap.bind(to: confirmTap).disposed(by: disposeBag)
        let output = viewModel.transform(input: .init(
            closeTapped: closeTap.asObservable(),
            chooseAnotherTapped: chooseAnotherTap.asObservable(),
            confirmTapped: confirmTap.asObservable()
        ))
        output.content
            .drive(with: self) { owner, content in owner.render(content) }
            .disposed(by: disposeBag)
        output.isSending
            .drive(with: self) { owner, sending in
                owner.confirmButton.update(
                    title: sending ? "Enviando…" : "Confirmar y enviar",
                    icon: UIImage(named: "gift_white")?.withRenderingMode(.alwaysOriginal)
                )
                owner.closeButton.isEnabled = !sending
                owner.chooseAnotherButton.isEnabled = !sending
            }
            .disposed(by: disposeBag)
        output.isConfirmEnabled.drive(confirmButton.rx.isEnabled).disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in owner.showToast(message: message) }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                owner.coordinator?.handleGiftConfirmationRoute(
                    route,
                    context: owner.viewModel.context
                )
            }
            .disposed(by: disposeBag)
    }

    private func render(_ content: GiftConfirmationContent) {
        giftNameLabel.text = content.gift.name
        recipientLabel.text = "Para \(content.recipientName)"
        costValueLabel.text = "\(content.gift.priceCoins) monedas"
        balanceValueLabel.text = "\(content.balanceAfterSending) monedas"
        balanceValueLabel.textColor = content.canAfford ? AppTheme.primaryText : AppTheme.gradientStart
        imageDisposeBag = DisposeBag()
        imageLoader.loadImage(from: content.gift.imageURL)
            .subscribe(with: self, onSuccess: { owner, image in
                owner.giftImageView.image = image
            })
            .disposed(by: imageDisposeBag)
    }

    private static func makeRowTitle(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 17, weight: .regular)
        return label
    }

    private static func makeRowValue() -> UILabel {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 17, weight: .bold)
        return label
    }

    private static func makeCoinView() -> UIImageView {
        let view = UIImageView(image: UIImage(named: "gift_coin")?.withRenderingMode(.alwaysOriginal))
        view.contentMode = .scaleAspectFit
        return view
    }
}
