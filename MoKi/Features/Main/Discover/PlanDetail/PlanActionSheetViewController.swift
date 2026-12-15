import RxCocoa
import RxSwift
import SnapKit
import UIKit

final class PlanActionSheetViewController:
    BaseViewController<PlanActionSheetViewModel>, SheetContentHeightProviding {
    private let onRoute: (PlanActionSheetRoute) -> Void

    private let grabberView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.white.withAlphaComponent(0.32)
        view.layer.cornerRadius = 2.5
        return view
    }()
    private let titleLabel = PlanActionSheetViewController.makeLabel(size: 28, weight: .bold)
    private let closeButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(
            UIImage(named: "close_circle_icon")?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        button.accessibilityLabel = "Cerrar confirmación"
        return button
    }()
    private let locationLabel = PlanActionSheetViewController.makeLabel(size: 24, weight: .bold)
    private let dateLabel = PlanActionSheetViewController.makeLabel(
        size: 18,
        weight: .regular,
        color: AppTheme.secondaryText
    )
    private let priceLabel = PlanActionSheetViewController.makeLabel(
        size: 18,
        weight: .regular,
        color: AppTheme.secondaryText
    )
    private let noteLabel = PlanActionSheetViewController.makeLabel(
        size: 17,
        weight: .regular,
        color: AppTheme.secondaryText
    )
    private let messageLabel = PlanActionSheetViewController.makeLabel(
        size: 18,
        weight: .regular,
        color: AppTheme.secondaryText
    )
    private let confirmButton = GradientButton(
        title: "Confirmar",
        iconPlacement: .trailing
    )
    private let secondaryButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitleColor(AppTheme.primaryText, for: .normal)
        button.titleLabel?.font = AppTheme.roundedFont(size: 17, weight: .regular)
        return button
    }()
    private let contentStack = UIStackView()

    init(
        viewModel: PlanActionSheetViewModel,
        onRoute: @escaping (PlanActionSheetRoute) -> Void
    ) {
        self.onRoute = onRoute
        super.init(viewModel: viewModel)
    }

    override func configureAppearance() {
        view.backgroundColor = AppTheme.fieldBackground
        view.layer.borderWidth = 1
        view.layer.borderColor = UIColor.white.withAlphaComponent(0.12).cgColor
    }

    override func buildViewHierarchy() {
        let header = UIStackView(arrangedSubviews: [titleLabel, closeButton])
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 12
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        closeButton.setContentHuggingPriority(.required, for: .horizontal)

        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 10
        contentStack.addArrangedSubview(header)
        contentStack.addArrangedSubview(locationLabel)
        contentStack.addArrangedSubview(dateLabel)
        contentStack.addArrangedSubview(priceLabel)
        contentStack.addArrangedSubview(noteLabel)
        contentStack.addArrangedSubview(messageLabel)
        contentStack.addArrangedSubview(confirmButton)
        contentStack.addArrangedSubview(secondaryButton)

        view.addSubview(grabberView)
        view.addSubview(contentStack)
    }

    override func makeConstraints() {
        grabberView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.centerX.equalToSuperview()
            make.width.equalTo(44)
            make.height.equalTo(5)
        }
        contentStack.snp.makeConstraints { make in
            make.top.equalTo(grabberView.snp.bottom).offset(12)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
            make.bottom.equalTo(view.safeAreaLayoutGuide).inset(16)
        }
        closeButton.snp.makeConstraints { make in
            make.width.height.equalTo(44)
        }
        confirmButton.snp.makeConstraints { make in
            make.height.greaterThanOrEqualTo(56)
        }
        secondaryButton.snp.makeConstraints { make in
            make.height.greaterThanOrEqualTo(44)
        }
    }

    override func bindViewModel() {
        let output = viewModel.transform(input: .init(
            closeTapped: closeButton.rx.tap.asObservable(),
            secondaryTapped: secondaryButton.rx.tap.asObservable(),
            confirmTapped: confirmButton.rx.tap.asObservable()
        ))
        output.content
            .drive(with: self, onNext: { owner, content in owner.update(content) })
            .disposed(by: disposeBag)
        output.route
            .emit(with: self, onNext: { owner, route in owner.onRoute(route) })
            .disposed(by: disposeBag)
    }

    private func update(_ content: PlanDetailConfirmationContent) {
        switch content {
        case let .join(location, dateTime, price):
            titleLabel.text = "Confirma tu lugar"
            locationLabel.text = location
            dateLabel.text = dateTime
            priceLabel.text = price
            noteLabel.text = "Unirse es gratis · Paga tu consumo en el lugar"
            messageLabel.isHidden = true
            secondaryButton.isHidden = true
            confirmButton.update(
                title: "Confirmar asistencia",
                icon: UIImage(named: "action_checkmark")?
                    .withRenderingMode(.alwaysOriginal)
            )
            contentStack.setCustomSpacing(24, after: titleLabel.superview ?? titleLabel)
            contentStack.setCustomSpacing(22, after: noteLabel)
        case let .cancel(date):
            titleLabel.text = "¿Cancelar esta cena?"
            locationLabel.isHidden = true
            dateLabel.isHidden = true
            priceLabel.isHidden = true
            noteLabel.isHidden = true
            messageLabel.text = "Tu lugar para el \(date) quedará disponible.\nNo hay cuota de registro que reembolsar."
            confirmButton.update(title: "Cancelar mi lugar")
            secondaryButton.setTitle("Conservar mi lugar", for: .normal)
            contentStack.setCustomSpacing(28, after: titleLabel.superview ?? titleLabel)
            contentStack.setCustomSpacing(24, after: messageLabel)
            contentStack.setCustomSpacing(4, after: confirmButton)
        }
    }

    private static func makeLabel(
        size: CGFloat,
        weight: UIFont.Weight,
        color: UIColor = AppTheme.primaryText
    ) -> UILabel {
        let label = UILabel()
        label.textColor = color
        label.font = AppTheme.roundedFont(size: size, weight: weight)
        label.numberOfLines = 0
        return label
    }
}
