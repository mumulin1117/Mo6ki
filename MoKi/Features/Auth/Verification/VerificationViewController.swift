import UIKit
import SnapKit
import RxCocoa
import RxSwift

final class VerificationViewController: BaseAuthViewController<VerificationViewModel> {
    private let email: String
    private weak var coordinator: AuthCoordinating?

    private let eyebrowLabel = UILabel()
    private let authMark = UIImageView(image: UIImage(named: "auth_mark"))
    private let titleLabel = UILabel()
    private let instructionLabel = UILabel()
    private let deliveryNoticeBox = UIView()
    private let deliveryNoticeLabel = UILabel()
    private let fieldLabel = UILabel()
    private let codeField = FormTextField(
        placeholder: "Ingresa el código de 6 dígitos",
        keyboardType: .numberPad
    )
    private let verifyButton = GradientButton(
        title: "Verificar y continuar",
        icon: UIImage(named: "right_arrow_icon"),
        iconPlacement: .trailing
    )
    private let resendButton = UIButton(type: .system)
    private let changeEmailButton = UIButton(type: .system)

    init(
        email: String,
        viewModel: VerificationViewModel,
        coordinator: AuthCoordinating
    ) {
        self.email = email
        self.coordinator = coordinator
        super.init(viewModel: viewModel)
    }

    override func buildViewHierarchy() {
        super.buildViewHierarchy()
        eyebrowLabel.text = "UN LUGAR PARA TI"
        eyebrowLabel.textColor = .white
        eyebrowLabel.font = AppTheme.roundedFont(size: 14, weight: .bold)
        eyebrowLabel.attributedText = NSAttributedString(
            string: "UN LUGAR PARA TI",
            attributes: [.kern: 2.3, .foregroundColor: UIColor.white,
                         .font: AppTheme.roundedFont(size: 14, weight: .bold)]
        )

        authMark.contentMode = .scaleAspectFit
        titleLabel.text = "Revisa tu bandeja de entrada."
        titleLabel.textColor = .white
        titleLabel.font = AppTheme.roundedFont(size: 34, weight: .bold)

        let instruction = NSMutableAttributedString(
            string: "Ingresa el código de 6 dígitos para\n",
            attributes: [.foregroundColor: AppTheme.secondaryText,
                         .font: AppTheme.roundedFont(size: 17, weight: .regular)]
        )
        instruction.append(NSAttributedString(
            string: email,
            attributes: [.foregroundColor: AppTheme.secondaryText,
                         .font: AppTheme.roundedFont(size: 17, weight: .bold)]
        ))
        instructionLabel.attributedText = instruction
        instructionLabel.numberOfLines = 2

        deliveryNoticeBox.backgroundColor = UIColor(red: 0.22, green: 0.20, blue: 0.23, alpha: 1)
        deliveryNoticeBox.layer.borderColor = UIColor(red: 0.83, green: 0.52, blue: 0.66, alpha: 1).cgColor
        deliveryNoticeBox.layer.borderWidth = 0

        let accentBar = UIView()
        accentBar.backgroundColor = UIColor(red: 0.83, green: 0.52, blue: 0.66, alpha: 1)
        deliveryNoticeBox.addSubview(accentBar)
        accentBar.snp.makeConstraints { make in
            make.leading.top.bottom.equalToSuperview()
            make.width.equalTo(2)
        }

        deliveryNoticeLabel.text = "Enviamos un código de verificación a tu correo.\nUsa el más reciente si solicitas otro."
        deliveryNoticeLabel.textColor = UIColor(red: 0.77, green: 0.71, blue: 0.76, alpha: 1)
        deliveryNoticeLabel.font = AppTheme.roundedFont(size: 14, weight: .regular)
        deliveryNoticeLabel.numberOfLines = 0
        deliveryNoticeLabel.setLineSpacing(7)
        deliveryNoticeBox.addSubview(deliveryNoticeLabel)
        deliveryNoticeLabel.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(UIEdgeInsets(top: 14, left: 16, bottom: 14, right: 12))
        }

        fieldLabel.text = "Código de verificación"
        fieldLabel.textColor = AppTheme.secondaryText
        fieldLabel.font = AppTheme.roundedFont(size: 16, weight: .regular)
        codeField.textContentType = .oneTimeCode
        codeField.accessibilityLabel = "Código de verificación"

        configureTextButton(resendButton, title: "Reenviar código")
        configureTextButton(changeEmailButton, title: "Cambiar correo")

        [eyebrowLabel, authMark, titleLabel, instructionLabel, deliveryNoticeBox,
         fieldLabel, codeField, verifyButton, resendButton, changeEmailButton]
            .forEach(contentView.addSubview)
    }

    private func configureTextButton(_ button: UIButton, title: String) {
        button.setTitle(title, for: .normal)
        button.setTitle(title, for: .disabled)
        button.setTitleColor(.white, for: .normal)
        button.setTitleColor(AppTheme.secondaryText, for: .disabled)
        button.titleLabel?.font = AppTheme.roundedFont(size: 16, weight: .regular)
    }

    override func makeConstraints() {
        super.makeConstraints()
        eyebrowLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(32)
            make.leading.trailing.equalToSuperview().inset(24)
        }
        authMark.snp.makeConstraints { make in
            make.top.equalTo(eyebrowLabel.snp.bottom).offset(29)
            make.leading.equalToSuperview().offset(24)
            make.width.height.equalTo(76)
        }
        titleLabel.snp.makeConstraints { make in
            make.top.equalTo(authMark.snp.bottom).offset(27)
            make.leading.trailing.equalToSuperview().inset(24)
        }
        instructionLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(20)
            make.leading.trailing.equalTo(titleLabel)
        }
        deliveryNoticeBox.snp.makeConstraints { make in
            make.top.equalTo(instructionLabel.snp.bottom).offset(26)
            make.leading.trailing.equalTo(titleLabel)
        }
        fieldLabel.snp.makeConstraints { make in
            make.top.equalTo(deliveryNoticeBox.snp.bottom).offset(26)
            make.leading.trailing.equalTo(titleLabel)
        }
        codeField.snp.makeConstraints { make in
            make.top.equalTo(fieldLabel.snp.bottom).offset(12)
            make.leading.trailing.equalTo(titleLabel)
        }
        verifyButton.snp.makeConstraints { make in
            make.top.equalTo(codeField.snp.bottom).offset(22)
            make.leading.trailing.equalTo(titleLabel)
        }
        resendButton.snp.makeConstraints { make in
            make.top.equalTo(verifyButton.snp.bottom).offset(12)
            make.centerX.equalToSuperview()
            make.height.equalTo(44)
        }
        changeEmailButton.snp.makeConstraints { make in
            make.top.equalTo(resendButton.snp.bottom).offset(8)
            make.centerX.equalToSuperview()
            make.height.equalTo(44)
            make.bottom.lessThanOrEqualToSuperview().inset(24)
        }
    }

    override func bindViewModel() {
        super.bindViewModel()
        let output = viewModel.transform(input: .init(
            code: codeField.rx.text.orEmpty.asObservable(),
            verifyTapped: verifyButton.rx.tap.asObservable(),
            resendTapped: resendButton.rx.tap.asObservable(),
            changeEmailTapped: changeEmailButton.rx.tap.asObservable()
        ))
        output.canVerify.drive(verifyButton.rx.isEnabled).disposed(by: disposeBag)
        output.canResend.drive(resendButton.rx.isEnabled).disposed(by: disposeBag)
        output.resendTitle
            .drive(with: self) { owner, title in
                UIView.performWithoutAnimation {
                    owner.resendButton.setTitle(title, for: .normal)
                    owner.resendButton.setTitle(title, for: .disabled)
                    owner.resendButton.layoutIfNeeded()
                }
            }
            .disposed(by: disposeBag)
        output.normalizedCode
            .drive(with: self) { owner, code in
                if owner.codeField.text != code { owner.codeField.text = code }
            }
            .disposed(by: disposeBag)

        output.errorMessage
            .emit(with: self) { owner, message in
                owner.showError(title: "Falló la autenticación", message: message)
            }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                switch route {
                case .authenticated:
                    owner.coordinator?.showAuthenticated()
                case .profileSetup:
                    owner.coordinator?.showProfileSetup(allowsBack: true)
                case .changeEmail:
                    owner.coordinator?.goBack()
                }
            }
            .disposed(by: disposeBag)
    }
}
