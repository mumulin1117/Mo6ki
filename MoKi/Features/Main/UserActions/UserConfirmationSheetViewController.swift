import RxCocoa
import RxSwift
import SnapKit
import UIKit

final class UserConfirmationSheetViewController:
    BaseViewController<UserConfirmationSheetViewModel>, SheetContentHeightProviding {
    private let onResult: (UserConfirmationResult) -> Void
    private let grabberView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.white.withAlphaComponent(0.32)
        view.layer.cornerRadius = 2.5
        return view
    }()
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 28, weight: .bold)
        label.numberOfLines = 0
        return label
    }()
    private let closeButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(
            UIImage(named: "close_circle_icon")?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        button.accessibilityLabel = "Cerrar confirmación"
        return button
    }()
    private let callIconView: UIImageView = {
        let view = UIImageView(
            image: UIImage(named: "friend_profile_video")?.withRenderingMode(.alwaysOriginal)
        )
        view.contentMode = .scaleAspectFit
        return view
    }()
    private let messageLabel: UILabel = {
        let label = UILabel()
        label.textColor = UIColor(red: 0.82, green: 0.80, blue: 0.82, alpha: 1)
        label.font = AppTheme.roundedFont(size: 20, weight: .regular)
        label.numberOfLines = 0
        return label
    }()
    private let callNotice = CallUnavailableNoticeView()
    private let confirmButton = GradientButton(title: "Confirmar", iconPlacement: .trailing)
    private let cancelButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitleColor(AppTheme.primaryText, for: .normal)
        button.titleLabel?.font = AppTheme.roundedFont(size: 17, weight: .regular)
        return button
    }()
    private let activityIndicator: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .medium)
        view.color = AppTheme.primaryText
        view.hidesWhenStopped = true
        return view
    }()
    private let contentStack = UIStackView()

    init(
        viewModel: UserConfirmationSheetViewModel,
        onResult: @escaping (UserConfirmationResult) -> Void
    ) {
        self.onResult = onResult
        super.init(viewModel: viewModel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }

    override func configureAppearance() {
        view.backgroundColor = AppTheme.fieldBackground
        view.layer.borderWidth = 1
        view.layer.borderColor = UIColor.white.withAlphaComponent(0.12).cgColor
    }

    override func buildViewHierarchy() {
        let header = UIStackView(arrangedSubviews: [titleLabel, closeButton])
        header.axis = .horizontal
        header.alignment = .top
        header.spacing = 12
        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 12
        contentStack.addArrangedSubview(header)
        contentStack.addArrangedSubview(callIconView)
        contentStack.addArrangedSubview(messageLabel)
        contentStack.addArrangedSubview(callNotice)
        contentStack.addArrangedSubview(confirmButton)
        contentStack.addArrangedSubview(cancelButton)
        contentStack.setCustomSpacing(28, after: header)
        contentStack.setCustomSpacing(28, after: callIconView)
        contentStack.setCustomSpacing(24, after: messageLabel)
        contentStack.setCustomSpacing(20, after: callNotice)
        view.addSubview(grabberView)
        view.addSubview(contentStack)
        view.addSubview(activityIndicator)
        closeButton.snp.makeConstraints { $0.width.height.equalTo(44) }
        callIconView.snp.makeConstraints { $0.height.equalTo(48) }
        confirmButton.snp.makeConstraints { $0.height.greaterThanOrEqualTo(56) }
        cancelButton.snp.makeConstraints { $0.height.greaterThanOrEqualTo(44) }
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
        activityIndicator.snp.makeConstraints { $0.center.equalTo(confirmButton) }
    }

    override func bindViewModel() {
        let output = viewModel.transform(input: .init(
            closeTapped: closeButton.rx.tap.asObservable(),
            cancelTapped: cancelButton.rx.tap.asObservable(),
            confirmTapped: confirmButton.rx.controlEvent(.touchUpInside).asObservable()
        ))
        output.kind
            .drive(with: self) { owner, kind in owner.update(kind) }
            .disposed(by: disposeBag)
        output.isLoading
            .drive(with: self) { owner, isLoading in
                isLoading ? owner.activityIndicator.startAnimating()
                    : owner.activityIndicator.stopAnimating()
                owner.confirmButton.isEnabled = !isLoading
                owner.cancelButton.isEnabled = !isLoading
            }
            .disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in owner.showToast(message: message) }
            .disposed(by: disposeBag)
        output.result
            .emit(with: self) { owner, result in owner.onResult(result) }
            .disposed(by: disposeBag)
    }

    private func update(_ kind: UserConfirmationKind) {
        let isCall: Bool
        switch kind {
        case .removeFriend:
            isCall = false
            titleLabel.text = "¿Eliminar amistad?"
            messageLabel.text =
                "Los mensajes, llamadas y regalos se detendrán hasta que vuelvan a ser amistades."
            confirmButton.update(
                title: "Eliminar amistad",
                icon: UIImage(named: "right_arrow_icon")?.withRenderingMode(.alwaysOriginal)
            )
            cancelButton.setTitle("Cancelar", for: .normal)
        case .block:
            isCall = false
            titleLabel.text = "¿Bloquear a esta persona?"
            messageLabel.text = "Esta persona no podrá enviarte mensajes, llamarte ni invitarte."
            confirmButton.update(
                title: "Bloquear persona",
                icon: UIImage(named: "right_arrow_icon")?.withRenderingMode(.alwaysOriginal)
            )
            cancelButton.setTitle("Cancelar", for: .normal)
        }
        callIconView.isHidden = !isCall
        callNotice.isHidden = !isCall
    }
}

private final class CallUnavailableNoticeView: UIView {
    init() {
        super.init(frame: .zero)
        backgroundColor = UIColor.white.withAlphaComponent(0.05)
        let accentView = UIView()
        accentView.backgroundColor = AppTheme.accent.withAlphaComponent(0.7)
        let label = UILabel()
        label.text = "Los mensajes y regalos siguen disponibles entre amistades aceptadas."
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 16, weight: .regular)
        label.numberOfLines = 0
        addSubview(accentView)
        addSubview(label)
        accentView.snp.makeConstraints { make in
            make.leading.top.bottom.equalToSuperview()
            make.width.equalTo(3)
        }
        label.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview().inset(16)
            make.leading.equalTo(accentView.snp.trailing).offset(16)
            make.trailing.equalToSuperview().inset(16)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }
}
