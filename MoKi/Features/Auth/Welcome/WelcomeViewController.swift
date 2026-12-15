import UIKit
import AuthenticationServices
import SnapKit
import RxCocoa
import RxSwift

final class WelcomeViewController: BaseAuthViewController<WelcomeViewModel>, NavigationBarHidden {
    private weak var coordinator: AuthCoordinating?
    private let agreementTextTapped = PublishRelay<Void>()
    private let documentTapped = PublishRelay<SettingsDocument>()
    private let appleAuthorizationRelay = PublishRelay<AppleAuthorizationInput>()
    private let appleAuthorizationErrorRelay = PublishRelay<Error>()
    private var authorizationController: ASAuthorizationController?

    private let brandLabel: UILabel = {
        let label = UILabel()
        label.text = "Mo6ki"
        label.textColor = .white
        label.font = UIFont(name: "Georgia-Bold", size: 33) ?? .boldSystemFont(ofSize: 33)
        return label
    }()

    private let taglineLabel: UILabel = {
        let label = UILabel()
        label.text = "Un lugar para ti."
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 14, weight: .regular)
        return label
    }()

    private let scrapbookView: UIImageView = {
        let imageView = UIImageView(image: UIImage(named: "welcome_scrapbook"))
        imageView.contentMode = .scaleAspectFit
        return imageView
    }()

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.numberOfLines = 2
        label.font = AppTheme.roundedFont(size: 34, weight: .bold)
        let text = NSMutableAttributedString(
            string: "Ven a cenar.\n",
            attributes: [.foregroundColor: UIColor.white]
        )
        text.append(NSAttributedString(
            string: "Quédate por la gente.",
            attributes: [.foregroundColor: AppTheme.accent]
        ))
        label.attributedText = text
        return label
    }()

    private let subtitleLabel: UILabel = {
        let label = UILabel()
        label.text = "Una buena velada empieza con un hola."
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 16, weight: .regular)
        return label
    }()

    private let agreementButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(
            UIImage(named: "welcome_checkbox")?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        button.imageView?.contentMode = .scaleAspectFit
        button.accessibilityLabel = "Aceptar el Acuerdo de usuario y la Política de privacidad"
        button.snp.makeConstraints { $0.width.height.equalTo(18) }
        return button
    }()

    private let agreementTextView: UITextView = {
        let view = UITextView()
        view.backgroundColor = .clear
        view.isEditable = false
        view.isSelectable = false
        view.isScrollEnabled = false
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.setContentHuggingPriority(.required, for: .vertical)
        view.setContentCompressionResistancePriority(.required, for: .vertical)
        let text = "Acepto el Acuerdo de usuario y la Política de privacidad."
        let attributed = NSMutableAttributedString(
            string: text,
            attributes: [
                .font: AppTheme.roundedFont(size: 14, weight: .regular),
                .foregroundColor: AppTheme.secondaryText
            ]
        )
        let linkAttributes: [NSAttributedString.Key: Any] = [
            .foregroundColor: AppTheme.accent,
            .underlineStyle: NSUnderlineStyle.single.rawValue
        ]
        let agreementRange = (text as NSString).range(of: "Acuerdo de usuario")
        let privacyRange = (text as NSString).range(of: "Política de privacidad")
        attributed.addAttributes(linkAttributes, range: agreementRange)
        attributed.addAttribute(.link, value: "moki://agreement", range: agreementRange)
        attributed.addAttributes(linkAttributes, range: privacyRange)
        attributed.addAttribute(.link, value: "moki://privacy", range: privacyRange)
        view.attributedText = attributed
        return view
    }()

    private let emailButton = GradientButton(
        title: "Continuar con correo",
        icon: UIImage(named: "email_icon")?.withRenderingMode(.alwaysTemplate)
    )

    private let appleButton: ASAuthorizationAppleIDButton = {
        let button = ASAuthorizationAppleIDButton(
            authorizationButtonType: .continue,
            authorizationButtonStyle: .white
        )
        button.cornerRadius = 29
        return button
    }()

    private let footnoteLabel: UILabel = {
        let label = UILabel()
        label.text = "Inicia sesión con un código de un solo uso. No necesitas contraseña."
        label.textColor = UIColor(red: 0.59, green: 0.57, blue: 0.61, alpha: 1)
        label.font = AppTheme.roundedFont(size: 12, weight: .regular)
        label.textAlignment = .center
        label.numberOfLines = 0
        return label
    }()

    init(viewModel: WelcomeViewModel, coordinator: AuthCoordinating) {
        self.coordinator = coordinator
        super.init(viewModel: viewModel)
    }

    override func buildViewHierarchy() {
        super.buildViewHierarchy()
        [scrapbookView, brandLabel, taglineLabel, titleLabel, subtitleLabel,
         agreementButton, agreementTextView, emailButton, footnoteLabel]
            .forEach(contentView.addSubview)
        agreementTextView.addGestureRecognizer(
            UITapGestureRecognizer(target: self, action: #selector(didTapAgreementText(_:)))
        )
        appleButton.addTarget(self, action: #selector(beginAppleAuthorization), for: .touchUpInside)
    }

    override func makeConstraints() {
        super.makeConstraints()
        scrapbookView.snp.makeConstraints { make in
            make.top.equalTo(contentView.safeAreaLayoutGuide).offset(27)
            make.centerX.equalToSuperview()
            make.width.equalToSuperview().inset(11).priority(.high)
            make.width.lessThanOrEqualTo(371)
            make.height.equalTo(scrapbookView.snp.width).multipliedBy(417.0 / 371.0)
        }
        brandLabel.snp.makeConstraints { make in
            make.top.equalTo(contentView.safeAreaLayoutGuide).offset(26)
            make.leading.equalToSuperview().offset(24)
        }
        taglineLabel.snp.makeConstraints { make in
            make.centerY.equalTo(brandLabel)
            make.trailing.equalToSuperview().inset(24)
        }
        titleLabel.snp.makeConstraints { make in
            make.top.equalTo(scrapbookView.snp.bottom).offset(6)
            make.leading.trailing.equalToSuperview().inset(24)
        }
        subtitleLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(14)
            make.leading.trailing.equalTo(titleLabel)
        }
        agreementButton.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(24)
            make.top.equalTo(subtitleLabel.snp.bottom).offset(24)
        }
        agreementTextView.snp.makeConstraints { make in
            make.leading.equalTo(agreementButton.snp.trailing).offset(9)
            make.trailing.equalToSuperview().inset(24)
            make.centerY.equalTo(agreementButton)
        }
        emailButton.snp.makeConstraints { make in
            make.top.equalTo(agreementTextView.snp.bottom).offset(16)
            make.leading.trailing.equalToSuperview().inset(24)
        }
        footnoteLabel.snp.makeConstraints { make in
            make.top.equalTo(emailButton.snp.bottom).offset(13)
            make.leading.trailing.equalToSuperview().inset(24)
            make.bottom.equalToSuperview().inset(22)
        }
    }

    override func bindViewModel() {
        super.bindViewModel()
        let agreementTap = Observable.merge(
            agreementButton.rx.tap.asObservable(),
            agreementTextTapped.asObservable()
        )
        let output = viewModel.transform(input: .init(
            agreementTapped: agreementTap,
            documentTapped: documentTapped.asObservable(),
            emailTapped: emailButton.rx.tap.asObservable(),
            appleAuthorization: appleAuthorizationRelay.asObservable(),
            appleAuthorizationError: appleAuthorizationErrorRelay.asObservable()
        ))

        output.isAgreed
            .drive(with: self) { owner, agreed in
                let imageName = agreed ? "welcome_checkbox_selected" : "welcome_checkbox"
                owner.agreementButton.setImage(
                    UIImage(named: imageName)?.withRenderingMode(.alwaysOriginal),
                    for: .normal
                )
                owner.agreementButton.accessibilityValue = agreed ? "Seleccionada" : "No seleccionada"
                owner.appleButton.alpha = agreed ? 1 : 0.45
            }
            .disposed(by: disposeBag)

        output.canSignIn
            .drive(with: self) { owner, canSignIn in
                owner.appleButton.isEnabled = canSignIn
                owner.emailButton.isEnabled = canSignIn
            }
            .disposed(by: disposeBag)

        output.errorMessage
            .emit(with: self) { owner, message in
                owner.showError(title: "No se pudo iniciar sesión con Apple", message: message)
            }
            .disposed(by: disposeBag)

        output.route
            .emit(with: self) { owner, route in
                switch route {
                case .accountConsent:
                    owner.coordinator?.showAccountConsent()
                case let .document(document):
                    owner.coordinator?.showDocument(document)
                case .authenticated:
                    owner.coordinator?.showAuthenticated()
                case .profileSetup:
                    owner.coordinator?.showProfileSetup(allowsBack: false)
                }
            }
            .disposed(by: disposeBag)
    }

    @objc private func beginAppleAuthorization() {
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        authorizationController = controller
        controller.performRequests()
    }

    @objc private func didTapAgreementText(_ gestureRecognizer: UITapGestureRecognizer) {
        let location = gestureRecognizer.location(in: agreementTextView)
        let textContainerLocation = CGPoint(
            x: location.x - agreementTextView.textContainerInset.left,
            y: location.y - agreementTextView.textContainerInset.top
        )
        let layoutManager = agreementTextView.layoutManager
        let textContainer = agreementTextView.textContainer
        layoutManager.ensureLayout(for: textContainer)
        let glyphIndex = layoutManager.glyphIndex(for: textContainerLocation, in: textContainer)

        if glyphIndex < layoutManager.numberOfGlyphs {
            let glyphRange = NSRange(location: glyphIndex, length: 1)
            let glyphRect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
            let characterIndex = layoutManager.characterIndexForGlyph(at: glyphIndex)

            if glyphRect.contains(textContainerLocation),
               characterIndex < agreementTextView.attributedText.length,
               let linkValue = agreementTextView.attributedText.attribute(
                   .link,
                   at: characterIndex,
                   effectiveRange: nil
               ) as? String {
                switch linkValue {
                case "moki://agreement":
                    documentTapped.accept(.terms)
                case "moki://privacy":
                    documentTapped.accept(.privacy)
                default:
                    break
                }
                return
            }
        }

        agreementTextTapped.accept(())
    }
}

extension WelcomeViewController: ASAuthorizationControllerDelegate {
    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        authorizationController = nil
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let identityToken = credential.identityToken,
              let authorizationCode = credential.authorizationCode
        else {
            appleAuthorizationErrorRelay.accept(AppleIdentityTokenError.invalidToken)
            return
        }
        let fullName = credential.fullName.flatMap {
            let value = PersonNameComponentsFormatter().string(from: $0)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? nil : value
        }
        appleAuthorizationRelay.accept(AppleAuthorizationInput(
            identityToken: identityToken,
            authorizationCode: authorizationCode,
            userIdentifier: credential.user,
            credentialEmail: credential.email,
            fullName: fullName
        ))
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        authorizationController = nil
        appleAuthorizationErrorRelay.accept(error)
    }
}

extension WelcomeViewController: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        view.window ?? ASPresentationAnchor()
    }
}
