import UIKit
import SnapKit
import RxCocoa
import RxSwift

final class EmailEntryViewController: BaseAuthViewController<EmailEntryViewModel> {
    private weak var coordinator: AuthCoordinating?
    private let titleLabel = UILabel()
    private let bodyLabel = UILabel()
    private let fieldLabel = UILabel()
    private let emailField = FormTextField(
        placeholder: "nombre@ejemplo.com",
        keyboardType: .emailAddress
    )
    private let continueButton = GradientButton(
        title: "Continuar",
        icon: UIImage(named: "right_arrow_icon"),
        iconPlacement: .trailing
    )

    init(viewModel: EmailEntryViewModel, coordinator: AuthCoordinating) {
        self.coordinator = coordinator
        super.init(viewModel: viewModel)
    }

    override func buildViewHierarchy() {
        super.buildViewHierarchy()
        titleLabel.text = "Tu correo.\nTu próxima cena."
        titleLabel.textColor = .white
        titleLabel.font = AppTheme.roundedFont(size: 34, weight: .bold)
        titleLabel.numberOfLines = 2

        bodyLabel.text = "Usaremos un código de un solo uso para iniciar sesión o\nayudarte a crear una cuenta. No necesitas\ncontraseña."
        bodyLabel.textColor = AppTheme.secondaryText
        bodyLabel.font = AppTheme.roundedFont(size: 17, weight: .regular)
        bodyLabel.numberOfLines = 3
        bodyLabel.setLineSpacing(10)

        fieldLabel.text = "Correo electrónico"
        fieldLabel.textColor = AppTheme.secondaryText
        fieldLabel.font = AppTheme.roundedFont(size: 16, weight: .regular)

        emailField.textContentType = .emailAddress
        emailField.returnKeyType = .continue
        emailField.accessibilityLabel = "Correo electrónico"

        [titleLabel, bodyLabel, fieldLabel, emailField, continueButton]
            .forEach(contentView.addSubview)
    }

    override func makeConstraints() {
        super.makeConstraints()
        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(40)
            make.leading.trailing.equalToSuperview().inset(24)
        }
        bodyLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(24)
            make.leading.trailing.equalTo(titleLabel)
        }
        fieldLabel.snp.makeConstraints { make in
            make.top.equalTo(bodyLabel.snp.bottom).offset(30)
            make.leading.trailing.equalTo(titleLabel)
        }
        emailField.snp.makeConstraints { make in
            make.top.equalTo(fieldLabel.snp.bottom).offset(12)
            make.leading.trailing.equalTo(titleLabel)
        }
        continueButton.snp.makeConstraints { make in
            make.top.equalTo(emailField.snp.bottom).offset(22)
            make.leading.trailing.equalTo(titleLabel)
            make.bottom.lessThanOrEqualToSuperview().inset(30)
        }
    }

    override func bindViewModel() {
        super.bindViewModel()
        let email = emailField.rx.text.orEmpty.share(replay: 1)
        let continueTap = Observable.merge(
            continueButton.rx.tap.asObservable(),
            emailField.rx.controlEvent(.editingDidEndOnExit).asObservable()
        )
        let output = viewModel.transform(input: .init(email: email, continueTapped: continueTap))
        output.canContinue.drive(continueButton.rx.isEnabled).disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in
                owner.showError(title: "No se pudo enviar el código", message: message)
            }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                switch route {
                case let .verification(email, retryAfterSeconds):
                    owner.coordinator?.showVerification(
                        email: email,
                        retryAfterSeconds: retryAfterSeconds
                    )
                }
            }
            .disposed(by: disposeBag)
    }
}
